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
    final artGradient = _artGradientForSeed(game.accentSeed);
    final borderColor = isStarting
        ? (awaitingHostConfirmation
                  ? CaskadeTokens.warning
                  : CaskadeTokens.accentAlt)
              .withValues(alpha: 0.7)
        : isStopping
        ? CaskadeTokens.danger.withValues(alpha: 0.7)
        : isRunning
        ? CaskadeTokens.accentAlt.withValues(alpha: 0.7)
        : CaskadeTokens.borderStrong;

    return Material(
      color: CaskadeTokens.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CaskadeTokens.radiusPanel),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: CaskadeTokens.surfaceHover,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Cover art swatch (replaced by synced thumbnail once FFI cache is wired).
              Container(
                width: 60,
                height: 76,
                decoration: BoxDecoration(
                  gradient: artGradient,
                  borderRadius: BorderRadius.circular(CaskadeTokens.radiusCard),
                  border: Border.all(color: CaskadeTokens.borderStrong),
                ),
                alignment: Alignment.bottomLeft,
                padding: const EdgeInsets.all(6),
                child: Text(
                  _monogram(game.title),
                  style: const TextStyle(
                    fontFamily: CaskadeTokens.fontDisplay,
                    color: CaskadeTokens.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 12),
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
                            style: const TextStyle(
                              color: CaskadeTokens.fg,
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
                                ? CaskadeTokens.warning
                                : CaskadeTokens.fgSubtle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${game.platform} · ${game.source} · ${game.formattedPlaytime}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CaskadeTokens.fgMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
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
                                    ? CaskadeTokens.warning
                                    : CaskadeTokens.accentAlt,
                              ),
                            ),
                            label: const Text('Starting…'),
                          )
                        else if (isStopping)
                          OutlinedButton.icon(
                            onPressed: null,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CaskadeTokens.danger,
                              side: BorderSide(
                                color: CaskadeTokens.danger.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            icon: const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CaskadeTokens.danger,
                              ),
                            ),
                            label: const Text('Stopping…'),
                          )
                        else if (isRunning)
                          OutlinedButton.icon(
                            onPressed: onPlayOrStop,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CaskadeTokens.danger,
                              side: BorderSide(
                                color: CaskadeTokens.danger.withValues(
                                  alpha: 0.5,
                                ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: CaskadeTokens.accentAlt.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
        border: Border.all(
          color: CaskadeTokens.accentAlt.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.play_circle_outline_rounded,
            size: 13,
            color: CaskadeTokens.accentAlt,
          ),
          const SizedBox(width: 5),
          Text(
            'Running now',
            style: CaskadeTheme.monoBadgeStyle.copyWith(
              color: CaskadeTokens.accentAlt,
            ),
          ),
        ],
      ),
    );
  }
}

/// Generates a rich art-inspired gradient derived strictly from Caskade tokens.
LinearGradient _artGradientForSeed(int seed) {
  const pairs = [
    (CaskadeTokens.indigo, CaskadeTokens.purple),
    (CaskadeTokens.cyan, CaskadeTokens.indigo),
    (CaskadeTokens.purple, CaskadeTokens.surfaceHover),
    (CaskadeTokens.violet, CaskadeTokens.cyan),
    (CaskadeTokens.orange, CaskadeTokens.violet),
    (CaskadeTokens.green, CaskadeTokens.indigo),
    (CaskadeTokens.amber, CaskadeTokens.purple),
  ];
  final pair = pairs[seed % pairs.length];
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pair.$1.withValues(alpha: 0.85), pair.$2.withValues(alpha: 0.55)],
  );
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
