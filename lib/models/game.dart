/// Library game summary synced from a connected Caskade instance.
enum GameStatus {
  installed('Installed'),
  available('Ready to Install'),
  emulated('Emulated'),
  missing('Missing');

  const GameStatus(this.label);
  final String label;

  bool get canPlay =>
      this == GameStatus.installed || this == GameStatus.emulated;
}

enum LibraryFilter {
  all('All Games'),
  installed('Installed'),
  recentlyPlayed('Recently Played'),
  emulated('Emulated'),
  favourites('Favourites');

  const LibraryFilter(this.label);
  final String label;
}

enum LibrarySort {
  recentlyPlayed('Recently played'),
  title('Title'),
  playtime('Playtime');

  const LibrarySort(this.label);
  final String label;
}

class GameSummary {
  const GameSummary({
    required this.id,
    required this.title,
    required this.platform,
    required this.source,
    required this.status,
    required this.playtime,
    required this.favourite,
    required this.accentSeed,
    this.lastPlayed,
    this.releaseYear,
    this.genres = const [],
    this.summary = '',
    this.streamApp,
  });

  final String id;
  final String title;
  final String platform;
  final String source;
  final GameStatus status;
  final Duration playtime;
  final bool favourite;
  final int accentSeed;
  final DateTime? lastPlayed;
  final int? releaseYear;
  final List<String> genres;
  final String summary;

  /// The game's app name on its instance's streaming host
  /// (`CompanionGame.streamApp`), which the phone's Moonlight starts it by;
  /// `null` when the host doesn't offer it.
  final String? streamApp;

  bool get canStream => streamApp != null;

  GameSummary copyWith({
    bool? favourite,
    Duration? playtime,
    DateTime? lastPlayed,
    GameStatus? status,
  }) {
    return GameSummary(
      id: id,
      title: title,
      platform: platform,
      source: source,
      status: status ?? this.status,
      playtime: playtime ?? this.playtime,
      favourite: favourite ?? this.favourite,
      accentSeed: accentSeed,
      lastPlayed: lastPlayed ?? this.lastPlayed,
      releaseYear: releaseYear,
      genres: genres,
      summary: summary,
      streamApp: streamApp,
    );
  }

  /// Human-readable playtime matching Caskade's concise formatting.
  String get formattedPlaytime {
    if (playtime.inMinutes < 1) return 'Never played';
    if (playtime.inHours < 1) return '${playtime.inMinutes} min';
    final hours = playtime.inHours;
    final mins = playtime.inMinutes.remainder(60);
    if (mins == 0 || hours >= 10) return '${hours}h';
    return '${hours}h ${mins}m';
  }
}
