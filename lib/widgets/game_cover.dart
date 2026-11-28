import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/thumbnail_cache.dart';
import '../models/game.dart';
import '../theme/caskade_tokens.dart';

/// Generates a rich art-inspired gradient derived strictly from Caskade tokens.
LinearGradient artGradientForSeed(int seed) {
  const pairs = [
    (CaskadeTokens.indigo, CaskadeTokens.purple),
    (CaskadeTokens.cyan, CaskadeTokens.indigo),
    (CaskadeTokens.purple, CaskadeTokens.surfaceHover),
    (CaskadeTokens.violet, CaskadeTokens.cyan),
    (CaskadeTokens.orange, CaskadeTokens.violet),
    (CaskadeTokens.green, CaskadeTokens.indigo),
    (CaskadeTokens.amber, CaskadeTokens.purple),
  ];
  final index = seed.abs() % pairs.length;
  final pair = pairs[index];
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pair.$1.withValues(alpha: 0.85), pair.$2.withValues(alpha: 0.55)],
  );
}

/// Derives a crisp 1-2 character display monogram for fallback game tiles.
String gameMonogram(String title) {
  final trimmed = title.trim();
  if (trimmed.isEmpty) return '?';
  final words = trimmed.split(RegExp(r'\s+'));
  if (words.length == 1) {
    return words.first
        .substring(0, words.first.length.clamp(0, 2))
        .toUpperCase();
  }
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}

/// Lazily loads and renders a cached 320 px game cover thumbnail, falling back
/// gracefully to the Nexus gradient monogram when artwork is unavailable,
/// offline & uncached, or fails to decode.
class GameCoverArt extends StatefulWidget {
  const GameCoverArt({
    required this.game,
    this.cache,
    this.width = 60,
    this.height = 76,
    this.borderRadius = CaskadeTokens.radiusCard,
    super.key,
  });

  final GameSummary game;
  final ThumbnailDiskCache? cache;
  final double width;
  final double height;
  final double borderRadius;

  @override
  State<GameCoverArt> createState() => _GameCoverArtState();
}

class _GameCoverArtState extends State<GameCoverArt> {
  Uint8List? _bytes;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _syncOrFetch();
  }

  @override
  void didUpdateWidget(covariant GameCoverArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game.id != widget.game.id ||
        oldWidget.cache != widget.cache) {
      _syncOrFetch();
    }
  }

  void _syncOrFetch() {
    final token = ++_loadToken;
    final cache = widget.cache;
    if (cache == null) {
      _bytes = null;
      return;
    }

    final warm = cache.peekMemory(widget.game.id, ThumbnailKind.cover);
    _bytes = warm;
    if (warm != null) {
      return;
    }

    unawaited(_loadAsync(cache, widget.game.id, token));
  }

  Future<void> _loadAsync(
    ThumbnailDiskCache cache,
    String gameId,
    int token,
  ) async {
    final loaded = await cache.get(gameId, ThumbnailKind.cover);
    if (!mounted || token != _loadToken || loaded == null) return;
    setState(() => _bytes = loaded);
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final radius = BorderRadius.circular(widget.borderRadius);
    final disableAnimations =
        palette.reduceEffects || MediaQuery.disableAnimationsOf(context);
    final bytes = _bytes;

    return ExcludeSemantics(
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _MonogramArtPlaceholder(
                game: widget.game,
                padding: const EdgeInsets.all(6),
                fontSize: 15,
              ),
              if (bytes != null)
                Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  width: widget.width,
                  height: widget.height,
                  cacheWidth: ThumbnailKind.cover.maxDimensionPx,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  frameBuilder:
                      (context, child, frame, wasSynchronouslyLoaded) {
                        if (wasSynchronouslyLoaded || disableAnimations) {
                          return child;
                        }
                        return AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: CaskadeTokens.motionFast,
                          curve: CaskadeTokens.easeOut,
                          child: child,
                        );
                      },
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: palette.borderStrong,
                      width: palette.isHighContrast ? 1.5 : 1.0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lazily loads and renders a cached 960 px game hero thumbnail behind a subtle
/// readability scrim for the Home hero card, falling back gracefully to the
/// Nexus gradient monogram when hero artwork is unavailable.
class GameHeroBanner extends StatefulWidget {
  const GameHeroBanner({
    required this.game,
    this.cache,
    this.height = 96,
    this.borderRadius = CaskadeTokens.radiusCard,
    super.key,
  });

  final GameSummary game;
  final ThumbnailDiskCache? cache;
  final double height;
  final double borderRadius;

  @override
  State<GameHeroBanner> createState() => _GameHeroBannerState();
}

class _GameHeroBannerState extends State<GameHeroBanner> {
  Uint8List? _bytes;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _syncOrFetch();
  }

  @override
  void didUpdateWidget(covariant GameHeroBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game.id != widget.game.id ||
        oldWidget.cache != widget.cache) {
      _syncOrFetch();
    }
  }

  void _syncOrFetch() {
    final token = ++_loadToken;
    final cache = widget.cache;
    if (cache == null) {
      _bytes = null;
      return;
    }

    final warm = cache.peekMemory(widget.game.id, ThumbnailKind.hero);
    _bytes = warm;
    if (warm != null) {
      return;
    }

    unawaited(_loadAsync(cache, widget.game.id, token));
  }

  Future<void> _loadAsync(
    ThumbnailDiskCache cache,
    String gameId,
    int token,
  ) async {
    final loaded = await cache.get(gameId, ThumbnailKind.hero);
    if (!mounted || token != _loadToken || loaded == null) return;
    setState(() => _bytes = loaded);
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final radius = BorderRadius.circular(widget.borderRadius);
    final disableAnimations =
        palette.reduceEffects || MediaQuery.disableAnimationsOf(context);
    final bytes = _bytes;

    return ExcludeSemantics(
      child: SizedBox(
        width: double.infinity,
        height: widget.height,
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _MonogramArtPlaceholder(
                game: widget.game,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                fontSize: 22,
              ),
              if (bytes != null)
                Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: widget.height,
                  cacheWidth: ThumbnailKind.hero.maxDimensionPx,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  frameBuilder:
                      (context, child, frame, wasSynchronouslyLoaded) {
                        if (wasSynchronouslyLoaded || disableAnimations) {
                          return child;
                        }
                        return AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: CaskadeTokens.motionFast,
                          curve: CaskadeTokens.easeOut,
                          child: child,
                        );
                      },
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              if (!palette.isHighContrast)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          palette.surfaceBase.withValues(
                            alpha: palette.isDark ? 0.58 : 0.32,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: palette.borderStrong,
                      width: palette.isHighContrast ? 1.5 : 1.0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonogramArtPlaceholder extends StatelessWidget {
  const _MonogramArtPlaceholder({
    required this.game,
    required this.padding,
    required this.fontSize,
  });

  final GameSummary game;
  final EdgeInsetsGeometry padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final pairs = <(Color, Color)>[
      (palette.accent, palette.statusEmulated),
      (palette.accentAlt, palette.accent),
      (palette.statusEmulated, palette.accentStrong),
      (palette.accentStrong, palette.accentAlt),
      (palette.statusAvailable, palette.accentStrong),
      (palette.statusInstalled, palette.accent),
      (palette.warning, palette.statusEmulated),
    ];
    final pair = pairs[game.accentSeed.abs() % pairs.length];
    final blended = Color.lerp(pair.$1, pair.$2, 0.35) ?? pair.$1;
    final monogramColor = accessibleForegroundFor(blended);
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        pair.$1.withValues(alpha: palette.isDark ? 0.85 : 0.92),
        pair.$2.withValues(alpha: palette.isDark ? 0.65 : 0.85),
      ],
    );
    return DecoratedBox(
      decoration: palette.isHighContrast
          ? BoxDecoration(color: palette.surfaceOverlay)
          : BoxDecoration(gradient: gradient),
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: padding,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              gameMonogram(game.title),
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.isHighContrast ? palette.fg : monogramColor,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
