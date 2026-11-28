import 'package:material_ui/material_ui.dart';

import '../data/thumbnail_cache.dart';
import '../l10n/l10n.dart';
import '../models/game.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import 'game_cover.dart';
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
    this.isSelected = false,
    this.isStarting = false,
    this.awaitingHostConfirmation = false,
    this.isStopping = false,
    this.thumbnailCache,
    super.key,
  });

  final GameSummary game;
  final bool isRunning;
  final bool canLaunch;
  final VoidCallback onTap;
  final VoidCallback onPlayOrStop;
  final VoidCallback onToggleFavourite;
  final bool isSelected;
  final bool isStarting;
  final bool awaitingHostConfirmation;
  final bool isStopping;
  final ThumbnailDiskCache? thumbnailCache;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final selectedAccent = palette.isDark ? palette.accentAlt : palette.accent;
    final borderColor = isStarting
        ? (awaitingHostConfirmation ? palette.warning : palette.accentAlt)
              .withValues(alpha: 0.7)
        : isStopping
        ? palette.danger.withValues(alpha: 0.7)
        : isRunning
        ? palette.accentAlt.withValues(alpha: 0.7)
        : isSelected
        ? selectedAccent.withValues(alpha: 0.85)
        : palette.borderStrong;
    final cardBackground = isSelected
        ? Color.alphaBlend(
            palette.accent.withValues(alpha: palette.isDark ? 0.14 : 0.1),
            palette.surfaceRaised,
          )
        : palette.surfaceRaised;

    return Material(
      color: cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.radiusPanel),
        side: BorderSide(color: borderColor, width: isSelected ? 1.5 : 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: palette.surfaceHover,
        child: Padding(
          padding: EdgeInsets.all(palette.cardPadding),
          child: Row(
            children: [
              GameCoverArt(
                game: game,
                cache: thumbnailCache,
                width: palette.isCompact ? 54 : 60,
                height: palette.isCompact ? 68 : 76,
                borderRadius: palette.radiusCard,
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
                              ? l10n.tooltipRemoveFromFavourites
                              : l10n.tooltipAddToFavourites,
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
                      '${game.platform} · ${game.source} · ${formatLocalizedGameDuration(game.playtime, l10n)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.fgMuted, fontSize: 12),
                    ),
                    SizedBox(height: palette.isCompact ? 6 : 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: isStarting
                                  ? StartingStatusBadge(
                                      awaitingConfirmation:
                                          awaitingHostConfirmation,
                                    )
                                  : isStopping
                                  ? const StoppingStatusBadge()
                                  : isRunning
                                  ? const _RunningPill()
                                  : GameStatusBadge(status: game.status),
                            ),
                          ),
                          const SizedBox(width: 8),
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
                              label: Text(l10n.statusStarting),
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
                              label: Text(l10n.statusStopping),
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
                              label: Text(l10n.actionStopConfirm),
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
                              label: Text(l10n.actionPlay),
                            ),
                        ],
                      ),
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
    final l10n = l10nOf(context);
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
          Flexible(
            child: Text(
              l10n.statusRunningNow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CaskadeTheme.monoBadgeStyle.copyWith(
                color: palette.accentAlt,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
