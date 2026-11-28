import 'package:flutter/foundation.dart';

import 'game.dart';

/// Formats a playtime or session [Duration] in Caskade's concise style.
String formatGameDuration(
  Duration duration, {
  String zeroLabel = 'Never played',
}) {
  if (duration.inSeconds <= 0) return zeroLabel;
  if (duration.inMinutes < 1) return '< 1 min';
  if (duration.inHours < 1) return '${duration.inMinutes} min';
  final hours = duration.inHours;
  final mins = duration.inMinutes.remainder(60);
  if (mins == 0 || hours >= 10) return '${hours}h';
  return '${hours}h ${mins}m';
}

/// Formats an install footprint in bytes into a concise human-readable label.
String formatInstallSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const kb = 1024.0;
  const mb = kb * 1024.0;
  const gb = mb * 1024.0;
  if (bytes >= gb) {
    final value = bytes / gb;
    return value >= 10
        ? '${value.toStringAsFixed(0)} GB'
        : '${value.toStringAsFixed(1)} GB';
  }
  if (bytes >= mb) {
    final value = bytes / mb;
    return value >= 10
        ? '${value.toStringAsFixed(0)} MB'
        : '${value.toStringAsFixed(1)} MB';
  }
  return '${(bytes / kb).round()} KB';
}

/// A specific install, store, or emulator entry for a game.
@immutable
class GameRelease {
  const GameRelease({
    required this.id,
    required this.label,
    required this.store,
    required this.platform,
    required this.status,
    required this.playtime,
    this.installSizeBytes,
    this.isPreferred = false,
  });

  final String id;
  final String label;
  final String store;
  final String platform;
  final GameStatus status;
  final Duration playtime;
  final int? installSizeBytes;
  final bool isPreferred;

  bool get canPlay => status.canPlay;

  String get formattedPlaytime => formatGameDuration(playtime);

  String? get formattedInstallSize {
    final size = installSizeBytes;
    if (size == null || size <= 0) return null;
    return formatInstallSize(size);
  }
}

/// Playtime contribution recorded for a single source (e.g. Steam, Local,
/// Emulated).
@immutable
class PlaytimeSource {
  const PlaytimeSource({required this.source, required this.playtime});

  final String source;
  final Duration playtime;

  String get formattedPlaytime => formatGameDuration(playtime, zeroLabel: '0m');
}

/// A recent play session synced from a paired Caskade device.
@immutable
class RecentPlaySession {
  const RecentPlaySession({
    required this.startedAt,
    required this.duration,
    required this.deviceName,
  });

  final DateTime startedAt;
  final Duration duration;
  final String deviceName;

  String get formattedDuration =>
      formatGameDuration(duration, zeroLabel: '< 1 min');
}

/// Cached read-only achievement summary synced from the desktop host.
@immutable
class AchievementSummary {
  const AchievementSummary({
    required this.unlocked,
    required this.total,
    this.recentUnlocked = const <String>[],
  });

  final int unlocked;
  final int total;
  final List<String> recentUnlocked;

  double get progress {
    if (total <= 0) return 0.0;
    return (unlocked / total).clamp(0.0, 1.0);
  }

  int get percentage => (progress * 100).round();
}

/// Read-only save sync summary synced from the desktop host.
@immutable
class SaveSummary {
  const SaveSummary({
    required this.slotCount,
    required this.locationLabel,
    this.lastSyncedAt,
    this.readOnlyNote = defaultReadOnlyNote,
  });

  static const String defaultReadOnlyNote =
      'Read-only overview from your paired Caskade host. Manage saves on desktop.';

  final int slotCount;
  final DateTime? lastSyncedAt;
  final String locationLabel;
  final String readOnlyNote;
}

/// Full game detail payload returned by `GetGameDetails` or synthesised from a
/// cached [GameSummary] when offline or talking to an older host.
@immutable
class GameDetails {
  const GameDetails({
    required this.gameId,
    this.releases = const <GameRelease>[],
    this.playtimeSources = const <PlaytimeSource>[],
    this.tags = const <String>[],
    this.ageRating,
    this.recentSessions = const <RecentPlaySession>[],
    this.achievements,
    this.saves,
    this.isFallback = false,
  });

  /// Builds graceful offline / backwards-compatible details from a cached
  /// [GameSummary] when the paired host is unreachable or does not yet expose
  /// `GetGameDetails`.
  factory GameDetails.fallbackFromSummary(GameSummary game) {
    return GameDetails(
      gameId: game.id,
      releases: <GameRelease>[
        GameRelease(
          id: '${game.id}:default',
          label: '${game.source} (${game.platform})',
          store: game.source,
          platform: game.platform,
          status: game.status,
          playtime: game.playtime,
          isPreferred: true,
        ),
      ],
      playtimeSources: game.playtime > Duration.zero
          ? <PlaytimeSource>[
              PlaytimeSource(source: game.source, playtime: game.playtime),
            ]
          : const <PlaytimeSource>[],
      tags: List<String>.unmodifiable(game.genres),
      isFallback: true,
    );
  }

  final String gameId;
  final List<GameRelease> releases;
  final List<PlaytimeSource> playtimeSources;
  final List<String> tags;
  final String? ageRating;
  final List<RecentPlaySession> recentSessions;
  final AchievementSummary? achievements;
  final SaveSummary? saves;

  /// Whether this detail snapshot was derived locally from a cached
  /// [GameSummary] rather than fetched via `GetGameDetails`.
  final bool isFallback;

  /// Preferred release selected by default when opening the game detail view.
  GameRelease? get preferredRelease {
    if (releases.isEmpty) return null;
    for (final release in releases) {
      if (release.isPreferred) return release;
    }
    for (final release in releases) {
      if (release.canPlay) return release;
    }
    return releases.first;
  }

  /// Total playtime derived from [playtimeSources], falling back to the sum of
  /// [releases] playtimes.
  Duration get totalPlaytime {
    if (playtimeSources.isNotEmpty) {
      var totalMs = 0;
      for (final source in playtimeSources) {
        totalMs += source.playtime.inMilliseconds;
      }
      return Duration(milliseconds: totalMs);
    }
    var totalMs = 0;
    for (final release in releases) {
      totalMs += release.playtime.inMilliseconds;
    }
    return Duration(milliseconds: totalMs);
  }

  /// Looks up a release by [releaseId], or returns `null` if absent.
  GameRelease? releaseById(String? releaseId) {
    if (releaseId == null) return null;
    for (final release in releases) {
      if (release.id == releaseId) return release;
    }
    return null;
  }
}
