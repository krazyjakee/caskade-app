import 'dart:async';
import 'dart:io';

import 'package:caskade_app/bridge_generated/protocol.dart' as bridge_protocol;
import 'package:caskade_app/data/install_queue_store.dart';
import 'package:caskade_app/models/install_request.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/state/install_queue_controller.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:caskade_app/widgets/qr_scanner_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

const String _tv = 'demo-living-room-tv';
const String _den = 'demo-den-pc';
const String _signedUrl =
    'https://cdn.example.com/games/celeste.zip?token=s3cr3t-signature';
const String _hash = '0123456789abcdef0123456789abcdef01234567';
const String _magnet = 'magnet:?xt=urn:btih:$_hash&dn=Outer+Wilds';

/// Holds `requestInstall` open until the test releases it.
class _GatedInstallTransport extends DemoCompanionTransport {
  Completer<void>? gate;
  int requestCalls = 0;

  @override
  Future<InstallRequestReceipt> requestInstall(
    String instanceId,
    InstallLink link,
  ) async {
    requestCalls++;
    final pending = gate;
    if (pending != null) await pending.future;
    return super.requestInstall(instanceId, link);
  }
}

Future<(CompanionController, InstallQueueController)> _setUp(
  DemoCompanionTransport transport, {
  InstallQueueStore? store,
}) async {
  final companion = CompanionController(transport: transport);
  await companion.initialize();
  final queue = InstallQueueController(
    companion: companion,
    store: store ?? InstallQueueStore.inMemory(),
    ownsStore: store == null,
  );
  addTearDown(() {
    queue.dispose();
    companion.dispose();
  });
  return (companion, queue);
}

void main() {
  group('InstallLink validation, unwrapping and redaction', () {
    test('accepts web and magnet links and unwraps caskade://install', () {
      final web = InstallLink.parse('  $_signedUrl  ');
      expect(web.url, _signedUrl);
      expect(web.kind, InstallLinkKind.web);
      expect(web.host, 'cdn.example.com');
      expect(web.inferredLabel, 'cdn.example.com');

      final magnet = InstallLink.parse(_magnet);
      expect(magnet.kind, InstallLinkKind.magnet);
      expect(magnet.inferredLabel, 'Outer Wilds');

      final wrapped = InstallLink.parse(
        'caskade://install?url=${Uri.encodeComponent(_signedUrl)}',
      );
      expect(wrapped.url, _signedUrl);
      expect(
        InstallLink.parse(
          'caskade:install?url=${Uri.encodeComponent(_magnet)}',
        ).kind,
        InstallLinkKind.magnet,
      );
      expect(
        InstallLink.parse('http://example.com/game.zip').host,
        'example.com',
      );
    });

    test('refuses local paths, file URLs and other schemes clearly', () {
      const cases = <String, InstallLinkError>{
        '': InstallLinkError.empty,
        'file:///etc/passwd': InstallLinkError.localPath,
        'caskade://install?path=%2Fhome%2Fme%2Fgame.exe':
            InstallLinkError.localPath,
        'caskade://install?url=file%3A%2F%2F%2Fetc%2Fpasswd':
            InstallLinkError.localPath,
        '/tmp/game.zip': InstallLinkError.localPath,
        r'C:\games\game.zip': InstallLinkError.localPath,
        r'\\host\share\game.exe': InstallLinkError.localPath,
        'ftp://example.com/game.zip': InstallLinkError.unsupportedScheme,
        'javascript:alert(1)': InstallLinkError.unsupportedScheme,
        'caskade://install': InstallLinkError.invalidDeepLink,
        'caskade://pair?t=caskadepairabcdefghijklmnop':
            InstallLinkError.invalidDeepLink,
        'https://user:pw@example.com/game.zip': InstallLinkError.invalidWebUrl,
        'magnet:?dn=Game': InstallLinkError.magnetWithoutHash,
      };
      for (final MapEntry(key: raw, value: expected) in cases.entries) {
        expect(InstallLink.validate(raw), expected, reason: raw);
      }
      expect(
        InstallLink.validate(
          'https://example.com/${'a' * InstallLink.maxBytes}',
        ),
        InstallLinkError.tooLong,
      );
      expect(InstallLink.isInstallDeepLink('caskade://install?path=x'), isTrue);
      expect(InstallLink.isInstallDeepLink('caskade://pair?t=x'), isFalse);
      expect(InstallLink.looksLikeInstallLink('file:///x'), isTrue);
      expect(InstallLink.looksLikeInstallLink('hello'), isFalse);
    });

    test('toString and diagnostics never contain the signed URL', () {
      final link = InstallLink.parse(_signedUrl);
      final item = InstallQueueItem(
        id: 'iq-1',
        targetInstanceId: _tv,
        url: _signedUrl,
        createdAt: DateTime.utc(2026, 11, 29),
        position: 0,
      );
      for (final text in <String>[
        link.toString(),
        item.toString(),
        QrScanSheetResult.install(link).toString(),
        InstallLink.redact(_signedUrl),
        const InstallLinkException(InstallLinkError.localPath).toString(),
      ]) {
        expect(text, isNot(contains('s3cr3t')));
        expect(text, isNot(contains('/games/')));
      }
      expect(item.safeHost, 'cdn.example.com');
      expect(
        InstallLink.redact('file:///etc/passwd'),
        InstallLink.redactedPlaceholder,
      );
    });
  });

  group('RequestInstall replies from the Rust bridge', () {
    test('map the request id and refusal codes', () {
      final receipt = mapInstallRequestReply(
        const bridge_protocol.CompanionEvent.commandResult(
          ok: true,
          requestId: 'req-1',
        ),
      );
      expect(receipt.requestId, 'req-1');

      for (final code in InstallRefusalCode.values) {
        expect(
          () => mapInstallRequestReply(
            bridge_protocol.CompanionEvent.commandResult(
              ok: false,
              message: 'No.',
              code: code.wireName,
            ),
          ),
          throwsA(
            isA<InstallRequestRefusedException>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', 'No.'),
          ),
        );
      }

      // Older hosts refuse without a code.
      expect(
        () => mapInstallRequestReply(
          const bridge_protocol.CompanionEvent.commandResult(ok: false),
        ),
        throwsA(
          isA<InstallRequestRefusedException>().having(
            (e) => e.code,
            'code',
            isNull,
          ),
        ),
      );
    });
  });

  group('InstallQueueController', () {
    test(
      'sends straight away to an online desktop that takes installs',
      () async {
        final transport = DemoCompanionTransport();
        final (_, queue) = await _setUp(transport);

        final submission = await queue.submit(
          InstallLink.parse(_signedUrl),
          targetInstanceId: _tv,
        );

        expect(submission.result, InstallSubmitResult.sent);
        expect(submission.item.status, InstallQueueStatus.sent);
        expect(submission.item.hostRequestId, 'demo-install-1');
        expect(transport.sentInstallRequests, [(_tv, _signedUrl)]);
        expect(queue.pendingCount, 0);

        final again = await queue.submit(
          InstallLink.parse(_signedUrl),
          targetInstanceId: _tv,
        );
        // Already sent, so it's a new request rather than a duplicate.
        expect(again.result, InstallSubmitResult.sent);
      },
    );

    test('queues for an offline desktop and ignores duplicates', () async {
      final transport = DemoCompanionTransport();
      final (_, queue) = await _setUp(transport);

      final submission = await queue.submit(
        InstallLink.parse(_magnet),
        targetInstanceId: _den,
      );
      expect(submission.result, InstallSubmitResult.queued);
      expect(submission.item.status, InstallQueueStatus.queued);
      expect(submission.item.lastError, InstallQueueError.unreachable);
      expect(submission.item.label, 'Outer Wilds');
      expect(transport.sentInstallRequests, isEmpty);
      expect(queue.pendingCount, 1);

      final duplicate = await queue.submit(
        InstallLink.parse(_magnet),
        targetInstanceId: _den,
      );
      expect(duplicate.result, InstallSubmitResult.duplicate);
      expect(queue.items, hasLength(1));
    });

    test('refusals keep the item as failed until it is retried', () async {
      final transport = DemoCompanionTransport()
        ..nextInstallRefusal = InstallRefusalCode.forbidden;
      final (_, queue) = await _setUp(transport);

      final refused = await queue.submit(
        InstallLink.parse(_signedUrl),
        targetInstanceId: _tv,
        label: 'Celeste',
      );
      expect(refused.result, InstallSubmitResult.refused);
      expect(refused.item.status, InstallQueueStatus.failed);
      expect(refused.item.lastError, 'forbidden');
      expect(refused.item.label, 'Celeste');
      expect(queue.pendingCount, 1);

      final retried = await queue.sendNow(refused.item.id);
      expect(retried?.result, InstallSubmitResult.sent);
      expect(queue.itemById(refused.item.id)?.status, InstallQueueStatus.sent);
      expect(transport.sentInstallRequests, hasLength(1));
    });

    test('change target, move to top, remove and clear', () async {
      final transport = DemoCompanionTransport();
      final (_, queue) = await _setUp(transport);

      final first = await queue.submit(
        InstallLink.parse(_magnet),
        targetInstanceId: _den,
      );
      final second = await queue.submit(
        InstallLink.parse('https://example.com/b.zip'),
        targetInstanceId: _den,
      );
      final third = await queue.submit(
        InstallLink.parse('https://example.com/c.zip'),
        targetInstanceId: _den,
      );
      expect(queue.items.map((i) => i.id), [
        first.item.id,
        second.item.id,
        third.item.id,
      ]);

      queue.moveToTop(third.item.id);
      expect(queue.items.first.id, third.item.id);

      queue.changeTarget(second.item.id, _tv);
      final moved = queue.itemById(second.item.id)!;
      expect(moved.targetInstanceId, _tv);
      expect(moved.status, InstallQueueStatus.queued);
      expect(moved.lastError, isNull);
      final sent = await queue.sendNow(second.item.id);
      expect(sent?.result, InstallSubmitResult.sent);
      expect(transport.sentInstallRequests, [
        (_tv, 'https://example.com/b.zip'),
      ]);

      queue.remove(first.item.id);
      expect(queue.itemById(first.item.id), isNull);

      expect(queue.hasCompleted, isTrue);
      queue.clearCompleted();
      expect(queue.items.map((i) => i.id), [third.item.id]);

      queue.clearAll();
      expect(queue.items, isEmpty);
      expect(queue.pendingCount, 0);
    });

    test('survives a reload from the same database file', () async {
      final dir = Directory.systemTemp.createTempSync('caskade_install_queue_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/install_queue.sqlite';

      final transport = DemoCompanionTransport();
      final companion = CompanionController(transport: transport);
      await companion.initialize();
      addTearDown(companion.dispose);

      final writerStore = InstallQueueStore.openFile(path);
      final writer = InstallQueueController(
        companion: companion,
        store: writerStore,
      );
      final queued = await writer.submit(
        InstallLink.parse(_signedUrl),
        targetInstanceId: _den,
        label: 'Celeste',
      );
      await writer.submit(InstallLink.parse(_magnet), targetInstanceId: _den);
      writer.moveToTop(writer.items.last.id);
      final before = writer.items;
      writer.dispose();
      writerStore.close();

      // A send interrupted by the app closing comes back as queued.
      final interrupted = InstallQueueStore.openFile(path);
      interrupted.save(
        queued.item.copyWith(status: InstallQueueStatus.sending),
      );
      interrupted.close();

      final readerStore = InstallQueueStore.openFile(path);
      final reader = InstallQueueController(
        companion: companion,
        store: readerStore,
        ownsStore: true,
      );
      addTearDown(reader.dispose);

      expect(reader.items.map((i) => i.id), before.map((i) => i.id));
      final restored = reader.itemById(queued.item.id)!;
      expect(restored.status, InstallQueueStatus.queued);
      expect(restored.url, _signedUrl);
      expect(restored.label, 'Celeste');
      expect(restored.targetInstanceId, _den);
      expect(restored.createdAt, queued.item.createdAt);
      expect(reader.pendingCount, 2);
    });

    test(
      'a desktop coming back prompts once and sends each item exactly once',
      () async {
        final transport = DemoCompanionTransport();
        final (companion, queue) = await _setUp(transport);

        await queue.submit(InstallLink.parse(_magnet), targetInstanceId: _den);
        await queue.submit(
          InstallLink.parse('https://example.com/b.zip'),
          targetInstanceId: _den,
        );
        expect(queue.reconnectPrompts, isEmpty);

        final woke = await companion.wakeInstance(_den);
        expect(woke, isTrue);
        expect(queue.reconnectPrompts, {_den});

        final results = await Future.wait([
          queue.sendAll(_den),
          queue.sendAll(_den),
        ]);
        expect(results.reduce((a, b) => a + b), 2);
        expect(queue.reconnectPrompts, isEmpty);
        expect(transport.sentInstallRequests, hasLength(2));
        expect(
          queue.items.every((i) => i.status == InstallQueueStatus.sent),
          isTrue,
        );

        expect(await queue.sendAll(_den), 0);
        expect(transport.sentInstallRequests, hasLength(2));
      },
    );

    test('an item being sent is never sent twice', () async {
      final transport = _GatedInstallTransport();
      final (_, queue) = await _setUp(transport);

      transport.gate = Completer<void>();
      final first = queue.submit(
        InstallLink.parse(_signedUrl),
        targetInstanceId: _tv,
      );
      await Future<void>.delayed(Duration.zero);
      final id = queue.items.single.id;
      expect(queue.items.single.status, InstallQueueStatus.sending);

      final second = await queue.sendNow(id);
      expect(second?.result, InstallSubmitResult.duplicate);

      transport.gate!.complete();
      expect((await first).result, InstallSubmitResult.sent);
      expect(transport.requestCalls, 1);
      expect(transport.sentInstallRequests, hasLength(1));
    });
  });
}
