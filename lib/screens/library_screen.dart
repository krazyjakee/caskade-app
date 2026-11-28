import 'package:material_ui/material_ui.dart';

import '../models/game.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/game_card.dart';
import '../widgets/status_badge.dart';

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
    final controller = widget.controller;
    final instance = controller.activeInstance;
    final games = controller.visibleGames;
    final canLaunch = instance != null && instance.link.isReachable;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: controller.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'Search games, platforms, or genres',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: CaskadeTokens.fgMuted,
                    ),
                    suffixIcon: controller.searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              controller.setSearchQuery('');
                            },
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: CaskadeTokens.fgMuted,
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
                color: CaskadeTokens.surfaceOverlay,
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
                                ? CaskadeTokens.accentAlt
                                : CaskadeTokens.fgMuted,
                          ),
                          const SizedBox(width: 8),
                          Text(sort.label),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    color: CaskadeTokens.surfaceOverlay,
                    borderRadius: BorderRadius.circular(
                      CaskadeTokens.radiusControl,
                    ),
                    border: Border.all(color: CaskadeTokens.borderStrong),
                  ),
                  child: const Icon(
                    Icons.sort_rounded,
                    color: CaskadeTokens.fg,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
        const SizedBox(height: 8),
        Expanded(
          child: games.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No games match that filter.',
                      style: TextStyle(
                        color: CaskadeTokens.fgMuted,
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: games.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final game = games[index];
                    final isRunning = instance?.runningGameId == game.id;
                    return GameListCard(
                      game: game,
                      isRunning: isRunning,
                      canLaunch: canLaunch,
                      onTap: () => _openDetails(context, game, isRunning),
                      onPlayOrStop: () {
                        if (isRunning) {
                          controller.stopRunningGame();
                        } else {
                          controller.launchGame(game.id);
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

  Future<void> _openDetails(
    BuildContext context,
    GameSummary game,
    bool isRunning,
  ) {
    final instance = widget.controller.activeInstance;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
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
                      style: const TextStyle(
                        color: CaskadeTokens.fg,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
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
                style: const TextStyle(
                  color: CaskadeTokens.fgMuted,
                  fontSize: 13,
                ),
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
                          color: CaskadeTokens.surfaceBase,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: CaskadeTokens.border),
                        ),
                        child: Text(
                          genre,
                          style: const TextStyle(
                            color: CaskadeTokens.fgMuted,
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
                  style: const TextStyle(
                    color: CaskadeTokens.fg,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: isRunning
                        ? OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.controller.stopRunningGame();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CaskadeTokens.danger,
                              side: BorderSide(
                                color: CaskadeTokens.danger.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.stop_rounded),
                            label: const Text('Stop game'),
                          )
                        : FilledButton.icon(
                            onPressed:
                                (instance != null &&
                                    instance.link.isReachable &&
                                    game.status.canPlay)
                                ? () {
                                    Navigator.of(context).pop();
                                    widget.controller.launchGame(game.id);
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
                      Navigator.of(context).pop();
                      widget.controller.toggleFavourite(game.id);
                    },
                    icon: Icon(
                      game.favourite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: game.favourite
                          ? CaskadeTokens.warning
                          : CaskadeTokens.fgMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
