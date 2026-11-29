import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/install_queue_store.dart';
import '../models/device.dart';
import '../models/install_request.dart';
import '../transport/companion_transport.dart';
import 'companion_controller.dart';

/// What happened to an install request handed to [InstallQueueController].
enum InstallSubmitResult {
  /// The desktop took it; it now waits for confirmation there.
  sent,

  /// The desktop is offline or not taking installs: saved to the queue.
  queued,

  /// The desktop refused it; it stays in the queue as failed.
  refused,

  /// The same link was already waiting for that desktop.
  duplicate,
}

/// The queue item and what happened to it.
typedef InstallSubmission = ({
  InstallQueueItem item,
  InstallSubmitResult result,
});

/// Install requests waiting on this phone for a paired desktop (#34).
///
/// Requests go straight to an online desktop that takes installs, and are
/// saved (persistently, via [InstallQueueStore]) for an offline one. When a
/// desktop with waiting requests comes back, it appears in
/// [reconnectPrompts] so the UI can offer to send them. Each request is sent
/// at most once at a time: items being sent are skipped by every other send.
class InstallQueueController extends ChangeNotifier {
  InstallQueueController({
    required CompanionController companion,
    required InstallQueueStore store,
    bool ownsStore = false,
    DateTime Function()? now,
  }) : _companion = companion,
       _store = store,
       _ownsStore = ownsStore,
       _now = now ?? DateTime.now {
    _items = _store.loadAll();
    // A send interrupted by the app closing never got its answer.
    for (final item in List<InstallQueueItem>.of(_items)) {
      if (item.status == InstallQueueStatus.sending) {
        _put(item.copyWith(status: InstallQueueStatus.queued));
      }
    }
    _companion.addListener(_handleCompanionChanged);
    _handleCompanionChanged();
  }

  final CompanionController _companion;
  final InstallQueueStore _store;
  final bool _ownsStore;
  final DateTime Function() _now;
  final math.Random _random = math.Random();
  final Set<String> _inFlight = <String>{};
  final Set<String> _reconnectPrompts = <String>{};
  Set<String> _readyInstanceIds = <String>{};
  List<InstallQueueItem> _items = const <InstallQueueItem>[];
  int _idSeq = 0;
  bool _disposed = false;

  CompanionController get companion => _companion;

  /// Every saved request in queue order.
  List<InstallQueueItem> get items => List.unmodifiable(_items);

  /// Requests that still need sending, for the badge.
  int get pendingCount => _items.where((item) => item.isPending).length;

  int pendingCountFor(String instanceId) => _items
      .where((item) => item.isPending && item.targetInstanceId == instanceId)
      .length;

  /// Whether any request has been sent and can be cleared.
  bool get hasCompleted =>
      _items.any((item) => item.status == InstallQueueStatus.sent);

  /// Online desktops that came back with requests waiting for them.
  Set<String> get reconnectPrompts => Set.unmodifiable(_reconnectPrompts);

  InstallQueueItem? itemById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Sends [link] to [targetInstanceId] now when it takes installs, or saves
  /// it to the queue.
  Future<InstallSubmission> submit(
    InstallLink link, {
    required String targetInstanceId,
    String? label,
  }) async {
    for (final item in _items) {
      if (item.isPending &&
          item.targetInstanceId == targetInstanceId &&
          item.url == link.url) {
        return (item: item, result: InstallSubmitResult.duplicate);
      }
    }
    final customLabel = label?.trim();
    final item = InstallQueueItem(
      id: _nextId(),
      targetInstanceId: targetInstanceId,
      url: link.url,
      label: (customLabel == null || customLabel.isEmpty)
          ? link.inferredLabel
          : customLabel,
      // Whole milliseconds, as stored, so items compare equal after reload.
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        _now().millisecondsSinceEpoch,
      ),
      position: _items.isEmpty
          ? 0
          : _items.map((item) => item.position).reduce(math.max) + 1,
    );
    _put(item);
    _notify();
    final outcome = await _dispatch(item.id);
    return outcome ?? (item: item, result: InstallSubmitResult.queued);
  }

  /// Sends one queued or failed request now.
  Future<InstallSubmission?> sendNow(String id) async {
    final item = itemById(id);
    if (item == null) return null;
    return _dispatch(id);
  }

  /// Sends every queued or failed request for [instanceId], in queue order.
  /// Returns how many the desktop took.
  Future<int> sendAll(String instanceId) async {
    _reconnectPrompts.remove(instanceId);
    _notify();
    final ids = [
      for (final item in _items)
        if (item.targetInstanceId == instanceId && item.isSendable) item.id,
    ];
    var sent = 0;
    for (final id in ids) {
      if (_disposed) break;
      final outcome = await _dispatch(id);
      if (outcome?.result == InstallSubmitResult.sent) sent++;
      // Stop once the desktop dropped: the rest stay queued for later.
      final target = _companion.pairedInstanceById(instanceId);
      if (target == null || !target.canSendInstallRequests) break;
    }
    return sent;
  }

  /// Hides the reconnect prompt for [instanceId] until it next comes back.
  void dismissReconnectPrompt(String instanceId) {
    if (_reconnectPrompts.remove(instanceId)) _notify();
  }

  /// Retargets a request; it goes back to waiting for the new desktop.
  void changeTarget(String id, String instanceId) {
    final item = itemById(id);
    if (item == null ||
        _inFlight.contains(id) ||
        item.targetInstanceId == instanceId) {
      return;
    }
    _put(
      item.copyWith(
        targetInstanceId: instanceId,
        status: InstallQueueStatus.queued,
        lastError: null,
        hostRequestId: null,
      ),
    );
    _refreshPrompts();
    _notify();
  }

  /// Moves a request to the front of the queue.
  void moveToTop(String id) {
    final item = itemById(id);
    if (item == null || _items.first.id == id) return;
    final top = _items.map((item) => item.position).reduce(math.min);
    _put(item.copyWith(position: top - 1));
    _notify();
  }

  /// Removes (cancels) a request. One being sent may still reach the
  /// desktop, where it waits for confirmation.
  void remove(String id) {
    if (itemById(id) == null) return;
    _items = [
      for (final item in _items)
        if (item.id != id) item,
    ];
    _store.delete(id);
    _refreshPrompts();
    _notify();
  }

  /// Removes every request the desktop already took.
  void clearCompleted() {
    if (!hasCompleted) return;
    _items = [
      for (final item in _items)
        if (item.status != InstallQueueStatus.sent) item,
    ];
    _store.deleteWithStatus(InstallQueueStatus.sent);
    _notify();
  }

  /// Removes every request except those being sent right now.
  void clearAll() {
    if (_items.isEmpty) return;
    for (final item in _items) {
      if (!_inFlight.contains(item.id)) _store.delete(item.id);
    }
    _items = [
      for (final item in _items)
        if (_inFlight.contains(item.id)) item,
    ];
    _reconnectPrompts.clear();
    _notify();
  }

  Future<InstallSubmission?> _dispatch(String id) async {
    final item = itemById(id);
    if (item == null) return null;
    if (_inFlight.contains(id) || !item.isSendable) {
      return (item: item, result: InstallSubmitResult.duplicate);
    }
    final target = _companion.pairedInstanceById(item.targetInstanceId);
    final String? waitReason = switch (target) {
      null => InstallQueueError.unknownDevice,
      PairedInstance(link: final reach) when !reach.isReachable =>
        InstallQueueError.unreachable,
      PairedInstance(canRequestInstall: false) =>
        InstallQueueError.notAccepting,
      _ => null,
    };
    final link = item.link;
    if (waitReason != null || link == null || target == null) {
      final waiting = item.copyWith(
        status: link == null
            ? InstallQueueStatus.failed
            : InstallQueueStatus.queued,
        lastError: link == null
            ? InstallRefusalCode.invalidUrl.wireName
            : waitReason,
      );
      _put(waiting);
      _notify();
      return (
        item: waiting,
        result: link == null
            ? InstallSubmitResult.refused
            : InstallSubmitResult.queued,
      );
    }

    _inFlight.add(id);
    _put(item.copyWith(status: InstallQueueStatus.sending, lastError: null));
    _notify();
    var next = item;
    var result = InstallSubmitResult.queued;
    try {
      final receipt = await _companion.requestInstall(target.id, link);
      next = item.copyWith(
        status: InstallQueueStatus.sent,
        lastError: null,
        hostRequestId: receipt.requestId,
      );
      result = InstallSubmitResult.sent;
    } on InstallRequestRefusedException catch (error) {
      next = item.copyWith(
        status: InstallQueueStatus.failed,
        lastError: error.code?.wireName ?? InstallQueueError.refused,
      );
      result = InstallSubmitResult.refused;
    } on CommandRefusedException {
      next = item.copyWith(
        status: InstallQueueStatus.failed,
        lastError: InstallQueueError.refused,
      );
      result = InstallSubmitResult.refused;
    } on Object {
      // The connection dropped: keep it for the next time the desktop is on.
      next = item.copyWith(
        status: InstallQueueStatus.queued,
        lastError: InstallQueueError.unreachable,
      );
      result = InstallSubmitResult.queued;
    } finally {
      _inFlight.remove(id);
    }
    if (_disposed) return (item: next, result: result);
    final current = itemById(id);
    if (current == null) {
      // Removed while sending: don't bring it back.
      _notify();
      return (item: next, result: result);
    }
    // Keep edits made while it was being sent (label, position).
    next = next.copyWith(label: current.label, position: current.position);
    _put(next);
    _notify();
    return (item: next, result: result);
  }

  void _handleCompanionChanged() {
    if (_disposed) return;
    final ready = <String>{
      for (final instance in _companion.pairedInstances)
        if (instance.canSendInstallRequests) instance.id,
    };
    var changed = false;
    for (final id in ready.difference(_readyInstanceIds)) {
      if (_hasSendable(id) && _reconnectPrompts.add(id)) changed = true;
    }
    for (final id in _readyInstanceIds.difference(ready)) {
      if (_reconnectPrompts.remove(id)) changed = true;
    }
    _readyInstanceIds = ready;
    if (changed) _notify();
  }

  void _refreshPrompts() {
    _reconnectPrompts.removeWhere((id) => !_hasSendable(id));
    for (final id in _readyInstanceIds) {
      if (_hasSendable(id)) _reconnectPrompts.add(id);
    }
  }

  bool _hasSendable(String instanceId) => _items.any(
    (item) =>
        item.targetInstanceId == instanceId &&
        item.isSendable &&
        !_inFlight.contains(item.id),
  );

  void _put(InstallQueueItem item) {
    final index = _items.indexWhere((existing) => existing.id == item.id);
    final next = List<InstallQueueItem>.of(_items);
    if (index == -1) {
      next.add(item);
    } else {
      next[index] = item;
    }
    next.sort((a, b) {
      final byPosition = a.position.compareTo(b.position);
      return byPosition != 0 ? byPosition : a.createdAt.compareTo(b.createdAt);
    });
    _items = next;
    _store.save(item);
  }

  String _nextId() {
    final stamp = _now().microsecondsSinceEpoch.toRadixString(36);
    final salt = _random.nextInt(1 << 32).toRadixString(36);
    return 'iq-$stamp-$salt-${_idSeq++}';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _companion.removeListener(_handleCompanionChanged);
    if (_ownsStore) _store.close();
    super.dispose();
  }
}
