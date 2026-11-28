import 'package:material_ui/material_ui.dart';

import '../models/game.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import 'status_badge.dart';

/// Compact art-forward game tile with remote Play / Stop and wait-state badges.
class GameListCard extends StatelessWidget {
  const GameListCard({
    required this.game,
    required this.isRunning,
    required this.canLaunch,
    required this.onTap,
    required this.onPlayOrStop,
    required this.onToggleFavourite,
    this.isStarting = false,
    this.awaitingHostConfirmation = false,
    this.isStopping = false,
    super.key,
  });

  final GameSummary game;
  final bool isRunning;
  final bool canLaunch;
  final VoidCallback onTap;
  final VoidCallback onPlayOrStop;
  final VoidCallback onToggleFavourite;
  final bool isStarting;
  final bool awaitingHostConfirmation;
  final bool isStopping;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final (artGradient, monogramColor) = _artGradientForSeed(
      game.accentSeed,
      palette,
    );
    final borderColor = isStarting
        ? (awaitingHostConfirmation ? palette.warning : palette.accentAlt)
              .withValues(alpha: 0.7)
        : isStopping
        ? palette.danger.withValues(alpha: 0.7)
        : isRunning
        ? palette.accentAlt.withValues(alpha: 0.7)
        : palette.borderStrong;

    return Material(
      color: palette.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.radiusPanel),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: palette.surfaceHover,
        child: Padding(
          padding: EdgeInsets.all(palette.cardPadding),
          child: Row(
            children: [
              // Cover art swatch (replaced by synced thumbnail once FFI cache is wired).
              Container(
                width: palette.isCompact ? 54 : 60,
                height: palette.isCompact ? 68 : 76,
                decoration: BoxDecoration(
                  gradient: artGradient,
                  borderRadius: BorderRadius.circular(palette.radiusCard),
                  border: Border.all(color: palette.borderStrong),
                ),
                alignment: Alignment.bottomLeft,
                padding: const EdgeInsets.all(6),
                child: Text(
                  _monogram(game.title),
                  style: TextStyle(
                    fontFamily: CaskadeTokens.fontDisplay,
                    color: monogramColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              SizedBox(width: palette.isCompact ? 10 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            game.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.fg,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: onToggleFavourite,
                          tooltip: game.favourite
                              ? 'Remove from favourites'
                              : 'Add to favourites',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            game.favourite
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 20,
                            color: game.favourite
                                ? palette.warning
                                : palette.fgSubtle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${game.platform} · ${game.source} · ${game.formattedPlaytime}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.fgMuted, fontSize: 12),
                    ),
                    SizedBox(height: palette.isCompact ? 6 : 8),
                    Row(
                      children: [
                        if (isStarting)
                          StartingStatusBadge(
                            awaitingConfirmation: awaitingHostConfirmation,
                          )
                        else if (isStopping)
                          const StoppingStatusBadge()
                        else if (isRunning)
                          const _RunningPill()
                        else
                          GameStatusBadge(status: game.status),
                        const Spacer(),
                        if (isStarting)
                          FilledButton.icon(
                            onPressed: null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            icon: SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: awaitingHostConfirmation
                                    ? palette.warning
                                    : palette.accentAlt,
                              ),
                            ),
                            label: const Text('Starting…'),
                          )
                        else if (isStopping)
                          OutlinedButton.icon(
                            onPressed: null,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.danger,
                              side: BorderSide(
                                color: palette.danger.withValues(alpha: 0.5),
                              ),
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            icon: SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: palette.danger,
                              ),
                            ),
                            label: const Text('Stopping…'),
                          )
                        else if (isRunning)
                          OutlinedButton.icon(
                            onPressed: onPlayOrStop,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.danger,
                              side: BorderSide(
                                color: palette.danger.withValues(alpha: 0.5),
                              ),
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            icon: const Icon(Icons.stop_rounded, size: 16),
                            label: const Text('Stop…'),
                          )
                        else if (game.status.canPlay)
                          FilledButton.icon(
                            onPressed: canLaunch ? onPlayOrStop : null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              size: 16,
                            ),
                            label: const Text('Play'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RunningPill extends StatelessWidget {
  const _RunningPill();

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.accentAlt.withValues(
          alpha: palette.isDark ? 0.16 : 0.12,
        ),
        borderRadius: BorderRadius.circular(palette.radiusControl),
        border: Border.all(color: palette.accentAlt.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.play_circle_outline_rounded,
            size: 13,
            color: palette.accentAlt,
          ),
          const SizedBox(width: 5),
          Text(
            'Running now',
            style: CaskadeTheme.monoBadgeStyle.copyWith(
              color: palette.accentAlt,
            ),
          ),
        ],
      ),
    );
  }
}

/// Generates a rich art-inspired gradient derived strictly from [palette]
/// tokens, along with a high-contrast monogram foreground colour.
(LinearGradient, Color) _artGradientForSeed(int seed, CaskadePalette palette) {
  final pairs = <(Color, Color)>[
    (palette.accent, palette.statusEmulated),
    (palette.accentAlt, palette.accent),
    (palette.statusEmulated, palette.accentStrong),
    (palette.accentStrong, palette.accentAlt),
    (palette.statusAvailable, palette.accentStrong),
    (palette.statusInstalled, palette.accent),
    (palette.warning, palette.statusEmulated),
  ];
  final pair = pairs[seed % pairs.length];
  final start = pair.$1;
  final end = pair.$2;
  final gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      start.withValues(alpha: palette.isDark ? 0.85 : 0.92),
      end.withValues(alpha: palette.isDark ? 0.65 : 0.85),
    ],
  );
  // Monogram sits at the bottom-left, near the blend of start and end.
  final blended = Color.lerp(start, end, 0.35) ?? start;
  return (gradient, accessibleForegroundFor(blended));
}

String _monogram(String title) {
  final words = title.trim().split(RegExp(r'\s+'));
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return words.first
        .substring(0, words.first.length.clamp(0, 2))
        .toUpperCase();
  }
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}
