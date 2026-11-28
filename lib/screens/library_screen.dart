import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/game.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/game_card.dart';
import '../widgets/launch_wait_banner.dart';
import '../widgets/status_badge.dart';
import '../widgets/stop_game_dialog.dart';

/// Library browser with instant search, filter chips, sort order, and one-press
/// remote Play / Stop on the connected Caskade instance.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({required this.controller, super.key});

  final CompanionController controller;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.controller.searchQuery,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final controller = widget.controller;
    final instance = controller.activeInstance;
    final pendingLaunch = controller.activePendingLaunch;
    final games = controller.visibleGames;
    final canLaunch =
        instance != null &&
        instance.link.isReachable &&
        !controller.isLaunching &&
        !controller.isStoppingGame;
    final horizontalPad = palette.isCompact ? 12.0 : 16.0;

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(horizontalPad, 8, horizontalPad, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: controller.setSearchQuery,
                  style: TextStyle(color: palette.fg),
                  decoration: InputDecoration(
                    hintText: 'Search games, platforms, or genres',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: palette.fgMuted,
                    ),
                    suffixIcon: controller.searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              controller.setSearchQuery('');
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: palette.fgMuted,
                            ),
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<LibrarySort>(
                tooltip: 'Sort library',
                initialValue: controller.sort,
                onSelected: controller.setSort,
                color: palette.surfaceOverlay,
                itemBuilder: (context) => [
                  for (final sort in LibrarySort.values)
                    PopupMenuItem(
                      value: sort,
                      child: Row(
                        children: [
                          Icon(
                            sort == controller.sort
                                ? Icons.check_rounded
                                : Icons.sort_rounded,
                            size: 16,
                            color: sort == controller.sort
                                ? palette.accentAlt
                                : palette.fgMuted,
                          ),
                          const SizedBox(width: 8),
                          Text(sort.label, style: TextStyle(color: palette.fg)),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    color: palette.surfaceOverlay,
                    borderRadius: BorderRadius.circular(palette.radiusInput),
                    border: Border.all(color: palette.borderStrong),
                  ),
                  child: Icon(Icons.sort_rounded, color: palette.fg),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: horizontalPad),
            itemCount: LibraryFilter.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final filter = LibraryFilter.values[index];
              final selected = controller.filter == filter;
              return ChoiceChip(
                label: Text(filter.label),
                selected: selected,
                showCheckmark: false,
                onSelected: (_) => controller.setFilter(filter),
              );
            },
          ),
        ),
        if (pendingLaunch != null)
          Padding(
            padding: EdgeInsets.fromLTRB(horizontalPad, 10, horizontalPad, 2),
            child: LaunchWaitBanner(pendingLaunch: pendingLaunch),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: games.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No games match that filter.',
                      style: TextStyle(color: palette.fgMuted, fontSize: 14),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPad,
                    4,
                    horizontalPad,
                    24,
                  ),
                  itemCount: games.length,
                  separatorBuilder: (_, _) =>
                      SizedBox(height: palette.listItemSpacing),
                  itemBuilder: (context, index) {
                    final game = games[index];
                    final isRunning = instance?.runningGameId == game.id;
                    final isStarting = controller.isLaunchingGame(game.id);
                    final isStopping = controller.isStoppingGameById(game.id);
                    return GameListCard(
                      game: game,
                      isRunning: isRunning,
                      isStarting: isStarting,
                      awaitingHostConfirmation:
                          isStarting &&
                          (pendingLaunch?.awaitingHostConfirmation ?? false),
                      isStopping: isStopping,
                      canLaunch: canLaunch,
                      thumbnailCache: controller.thumbnailCache,
                      onTap: () => _openDetails(context, game),
                      onPlayOrStop: () {
                        if (isRunning) {
                          unawaited(
                            _confirmStop(
                              context,
                              game.title,
                              instance?.name ?? 'your computer',
                            ),
                          );
                        } else {
                          unawaited(controller.launchGame(game.id));
                        }
                      },
                      onToggleFavourite: () =>
                          controller.toggleFavourite(game.id),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _confirmStop(
    BuildContext context,
    String gameTitle,
    String instanceName,
  ) async {
    final confirmed = await confirmStopGameDialog(
      context,
      gameTitle: gameTitle,
      instanceName: instanceName,
    );
    if (confirmed) {
      await widget.controller.stopRunningGame();
    }
  }

  Future<void> _openDetails(BuildContext context, GameSummary initialGame) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: widget.controller,
        builder: (sheetContext, _) {
          final palette = CaskadePalette.of(sheetContext);
          final controller = widget.controller;
          final instance = controller.activeInstance;
          final pendingLaunch = controller.activePendingLaunch;
          GameSummary game = initialGame;
          for (final item in controller.allGames) {
            if (item.id == initialGame.id) {
              game = item;
              break;
            }
          }
          final isRunning = instance?.runningGameId == game.id;
          final isStarting = controller.isLaunchingGame(game.id);
          final isStopping = controller.isStoppingGameById(game.id);
          final awaitingConfirmation =
              isStarting && (pendingLaunch?.awaitingHostConfirmation ?? false);
          final canLaunch =
              instance != null &&
              instance.link.isReachable &&
              game.status.canPlay &&
              !controller.isLaunching &&
              !controller.isStoppingGame;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          game.title,
                          style: TextStyle(
                            fontFamily: CaskadeTokens.fontDisplay,
                            color: palette.fg,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isStarting)
                        StartingStatusBadge(
                          awaitingConfirmation: awaitingConfirmation,
                        )
                      else if (isStopping)
                        const StoppingStatusBadge()
                      else
                        GameStatusBadge(status: game.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      game.platform,
                      game.source,
                      if (game.releaseYear != null) '${game.releaseYear}',
                      game.formattedPlaytime,
                    ].join(' · '),
                    style: TextStyle(color: palette.fgMuted, fontSize: 13),
                  ),
                  if (game.genres.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final genre in game.genres)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surfaceBase,
                              borderRadius: BorderRadius.circular(
                                palette.radiusCard.clamp(2.0, 10.0),
                              ),
                              border: Border.all(color: palette.border),
                            ),
                            child: Text(
                              genre,
                              style: TextStyle(
                                color: palette.fgMuted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (game.summary.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      game.summary,
                      style: TextStyle(
                        color: palette.fg,
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ],
                  if (isStarting && pendingLaunch != null) ...[
                    const SizedBox(height: 14),
                    LaunchWaitBanner(pendingLaunch: pendingLaunch),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: isStarting
                            ? FilledButton.icon(
                                onPressed: null,
                                icon: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: awaitingConfirmation
                                        ? palette.warning
                                        : palette.accentAlt,
                                  ),
                                ),
                                label: const Text('Starting…'),
                              )
                            : isStopping
                            ? OutlinedButton.icon(
                                onPressed: null,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.danger,
                                  side: BorderSide(
                                    color: palette.danger.withValues(
                                      alpha: 0.55,
                                    ),
                                  ),
                                ),
                                icon: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: palette.danger,
                                  ),
                                ),
                                label: const Text('Stopping…'),
                              )
                            : isRunning
                            ? OutlinedButton.icon(
                                onPressed: () async {
                                  final confirmed = await confirmStopGameDialog(
                                    sheetContext,
                                    gameTitle: game.title,
                                    instanceName:
                                        instance?.name ?? 'your computer',
                                  );
                                  if (!confirmed) return;
                                  if (sheetContext.mounted) {
                                    Navigator.of(sheetContext).pop();
                                  }
                                  await controller.stopRunningGame();
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.danger,
                                  side: BorderSide(
                                    color: palette.danger.withValues(
                                      alpha: 0.55,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.stop_rounded),
                                label: const Text('Stop…'),
                              )
                            : FilledButton.icon(
                                onPressed: canLaunch
                                    ? () {
                                        Navigator.of(sheetContext).pop();
                                        unawaited(
                                          controller.launchGame(game.id),
                                        );
                                      }
                                    : null,
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(
                                  instance != null
                                      ? 'Play on ${instance.name}'
                                      : 'Play',
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.outlined(
                        tooltip: game.favourite
                            ? 'Remove from favourites'
                            : 'Add to favourites',
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          unawaited(controller.toggleFavourite(game.id));
                        },
                        icon: Icon(
                          game.favourite
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: game.favourite
                              ? palette.warning
                              : palette.fgMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
