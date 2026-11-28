import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/library_cache.dart';
import '../l10n/l10n.dart';
import '../models/game.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/game_card.dart';
import '../widgets/hud_panel.dart';
import '../widgets/launch_wait_banner.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/stop_game_dialog.dart';
import 'game_detail_screen.dart';

/// Library browser with instant search, filter chips, sort order, one-press
/// remote Play / Stop, and an inline Quick Look side panel on wide tablet
/// viewports.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({required this.controller, super.key});

  /// Key attached to the inline tablet Quick Look side panel when displayed.
  static const Key quickLookPanelKey = ValueKey<String>(
    'library-quick-look-panel',
  );

  final CompanionController controller;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  static const _listPaneKey = ValueKey<String>('library-list-pane');

  late final TextEditingController _searchController;
  late final ScrollController _listScrollController;
  String? _selectedGameId;
  GameSummary? _selectedGameSnapshot;
  String? _selectedInstanceId;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.controller.searchQuery,
    );
    _listScrollController = ScrollController();
    _selectedInstanceId = widget.controller.activeInstance?.id;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final controller = widget.controller;
    final instance = controller.activeInstance;
    final pendingLaunch = controller.activePendingLaunch;
    final totalGames = controller.totalVisibleGames;
    final isOfflineCached =
        !controller.isSyncingLibrary &&
        (instance == null || !instance.link.isReachable) &&
        controller.totalCachedGames > 0;
    final canLaunch =
        instance != null &&
        instance.link.isReachable &&
        !controller.isLaunching &&
        !controller.isStoppingGame;
    final horizontalPad = palette.isCompact ? 12.0 : 16.0;
    final filterBarHeight = math.max(
      kMinInteractiveDimension,
      textScaler.scale(13.0) + 28.0,
    );
    final usePrototypeItem = textScaler.scale(14.0) <= 16.0;

    final currentInstanceId = instance?.id;
    GameSummary? selectedGame;
    if (_selectedGameId != null) {
      final liveGame = controller.gameById(_selectedGameId!);
      if (liveGame != null) {
        selectedGame = liveGame;
        _selectedGameSnapshot = liveGame;
        _selectedInstanceId = currentInstanceId;
      } else if (_selectedInstanceId == currentInstanceId) {
        selectedGame = _selectedGameSnapshot;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = MediaQuery.sizeOf(context).width;
        final isSplit =
            CaskadeBreakpoints.isWideSplitViewport(viewportWidth) &&
            constraints.maxWidth >= 680;
        final quickLookWidth = (constraints.maxWidth * 0.42).clamp(
          340.0,
          440.0,
        );

        final listPane = Column(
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
                        hintText: l10n.librarySearchHint,
                        prefixIcon: ExcludeSemantics(
                          child: Icon(
                            Icons.search_rounded,
                            color: palette.fgMuted,
                          ),
                        ),
                        suffixIcon: controller.searchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: l10n.tooltipClearSearch,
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
                    tooltip: l10n.librarySortTooltip,
                    initialValue: controller.sort,
                    onSelected: controller.setSort,
                    color: palette.surfaceOverlay,
                    itemBuilder: (context) => [
                      for (final sort in LibrarySort.values)
                        PopupMenuItem(
                          value: sort,
                          child: Row(
                            children: [
                              ExcludeSemantics(
                                child: Icon(
                                  sort == controller.sort
                                      ? Icons.check_rounded
                                      : Icons.sort_rounded,
                                  size: 16,
                                  color: sort == controller.sort
                                      ? palette.accentAlt
                                      : palette.fgMuted,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  sort.localizedLabel(l10n),
                                  style: TextStyle(color: palette.fg),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    child: Semantics(
                      container: true,
                      label: l10n.librarySortTooltip,
                      button: true,
                      excludeSemantics: true,
                      child: Container(
                        height: kMinInteractiveDimension,
                        width: kMinInteractiveDimension,
                        decoration: BoxDecoration(
                          color: palette.surfaceOverlay,
                          borderRadius: BorderRadius.circular(
                            palette.radiusInput,
                          ),
                          border: Border.all(
                            color: palette.borderStrong,
                            width: palette.isHighContrast ? 1.5 : 1.0,
                          ),
                        ),
                        child: Icon(Icons.sort_rounded, color: palette.fg),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: filterBarHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                itemCount: LibraryFilter.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final filter = LibraryFilter.values[index];
                  final selected = controller.filter == filter;
                  return ChoiceChip(
                    label: Text(filter.localizedLabel(l10n)),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) => controller.setFilter(filter),
                  );
                },
              ),
            ),
            if (controller.isSyncingLibrary || isOfflineCached)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  8,
                  horizontalPad,
                  0,
                ),
                child: _LibrarySyncStrip(
                  isSyncing: controller.isSyncingLibrary,
                  syncedCount: controller.syncedLibraryCount,
                  expectedTotal: controller.syncExpectedTotal,
                  cachedCount: controller.totalCachedGames,
                  visibleCount: totalGames,
                ),
              ),
            if (pendingLaunch != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  10,
                  horizontalPad,
                  2,
                ),
                child: LaunchWaitBanner(pendingLaunch: pendingLaunch),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: totalGames == 0
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          controller.isSyncingLibrary
                              ? l10n.librarySyncingLabel
                              : l10n.libraryNoMatchingGames,
                          style: TextStyle(
                            color: palette.fgMuted,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      key: CaskadeScrollKeys.libraryList,
                      controller: _listScrollController,
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        4,
                        horizontalPad,
                        24,
                      ),
                      itemCount: totalGames,
                      prototypeItem: usePrototypeItem
                          ? Padding(
                              padding: EdgeInsets.only(
                                bottom: palette.listItemSpacing,
                              ),
                              child: const _GameListCardSkeleton(),
                            )
                          : null,
                      itemBuilder: (context, index) {
                        final game = controller.gameAtVisibleIndex(index);
                        if (game == null) {
                          controller.ensureVisiblePageLoaded(index);
                          return Padding(
                            padding: EdgeInsets.only(
                              bottom: palette.listItemSpacing,
                            ),
                            child: const _GameListCardSkeleton(),
                          );
                        }
                        final isRunning = instance?.runningGameId == game.id;
                        final isStarting = controller.isLaunchingGame(game.id);
                        final isStopping = controller.isStoppingGameById(
                          game.id,
                        );
                        final isSelected =
                            isSplit && selectedGame?.id == game.id;
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: palette.listItemSpacing,
                          ),
                          child: GameListCard(
                            game: game,
                            isRunning: isRunning,
                            isSelected: isSelected,
                            isStarting: isStarting,
                            awaitingHostConfirmation:
                                isStarting &&
                                (pendingLaunch?.awaitingHostConfirmation ??
                                    false),
                            isStopping: isStopping,
                            canLaunch: canLaunch,
                            thumbnailCache: controller.thumbnailCache,
                            onTap: () =>
                                _handleGameTap(context, game, isSplit: isSplit),
                            onPlayOrStop: () {
                              if (isRunning) {
                                unawaited(
                                  _confirmStop(
                                    context,
                                    game.title,
                                    instance?.name ?? l10n.fallbackYourComputer,
                                  ),
                                );
                              } else {
                                unawaited(controller.launchGame(game.id));
                              }
                            },
                            onToggleFavourite: () =>
                                controller.toggleFavourite(game.id),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(key: _listPaneKey, child: listPane),
            if (isSplit) ...[
              VerticalDivider(width: 1, thickness: 1, color: palette.border),
              SizedBox(
                key: LibraryScreen.quickLookPanelKey,
                width: quickLookWidth,
                child: _QuickLookSidePanel(
                  controller: controller,
                  selectedGame: selectedGame,
                  onClearSelection: () {
                    setState(() {
                      _selectedGameId = null;
                      _selectedGameSnapshot = null;
                    });
                  },
                  onOpenFullPage: selectedGame == null
                      ? null
                      : () => unawaited(_openDetails(context, selectedGame!)),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  void _handleGameTap(
    BuildContext context,
    GameSummary game, {
    required bool isSplit,
  }) {
    setState(() {
      _selectedGameId = game.id;
      _selectedGameSnapshot = game;
      _selectedInstanceId = widget.controller.activeInstance?.id;
    });
    if (!isSplit) {
      unawaited(_openDetails(context, game));
    }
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
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => GameDetailScreen(
          controller: widget.controller,
          gameId: initialGame.id,
          initialGame: initialGame,
        ),
      ),
    );
  }
}

/// Inline Quick Look side panel shown alongside the Library list on wide
/// tablet and iPad viewports.
class _QuickLookSidePanel extends StatelessWidget {
  const _QuickLookSidePanel({
    required this.controller,
    required this.selectedGame,
    required this.onClearSelection,
    this.onOpenFullPage,
  });

  final CompanionController controller;
  final GameSummary? selectedGame;
  final VoidCallback onClearSelection;
  final VoidCallback? onOpenFullPage;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final panelPad = palette.isCompact ? 12.0 : 16.0;
    final game = selectedGame;

    return ColoredBox(
      color: palette.isHighContrast
          ? palette.surfaceRaisedSolid
          : palette.surfaceRaisedSolid.withValues(
              alpha: palette.isDark ? 0.55 : 0.7,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(panelPad, 6, 8, 6),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.view_sidebar_outlined,
                    size: 16,
                    color: palette.isDark ? palette.accentAlt : palette.accent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.libraryQuickLookHeader,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CaskadeTheme.hudLabelStyle.copyWith(
                        color: palette.fgMuted,
                      ),
                    ),
                  ),
                ),
                if (game != null && onOpenFullPage != null)
                  IconButton(
                    tooltip: l10n.libraryQuickLookOpenFullPageTooltip,
                    onPressed: onOpenFullPage,
                    icon: Icon(
                      Icons.open_in_full_rounded,
                      size: 18,
                      color: palette.fgMuted,
                    ),
                  ),
                if (game != null)
                  IconButton(
                    tooltip: l10n.libraryQuickLookCloseTooltip,
                    onPressed: onClearSelection,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: palette.fgMuted,
                    ),
                  ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: palette.isHighContrast
                ? palette.borderStrong
                : palette.border,
          ),
          Expanded(
            child: game == null
                ? Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(panelPad),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: HudPanel(
                          showCorners: true,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ExcludeSemantics(
                                child: Icon(
                                  Icons.sports_esports_outlined,
                                  size: 34,
                                  color: palette.isDark
                                      ? palette.accentAlt
                                      : palette.accent,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Semantics(
                                header: true,
                                child: Text(
                                  l10n.libraryQuickLookTitle,
                                  style: TextStyle(
                                    fontFamily: CaskadeTokens.fontDisplay,
                                    color: palette.fg,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                l10n.libraryQuickLookEmptyBody,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: palette.fgMuted,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : GameDetailView(
                    key: ValueKey<String>('quick-look-${game.id}'),
                    controller: controller,
                    gameId: game.id,
                    initialGame: game,
                    padding: EdgeInsets.fromLTRB(panelPad, 12, panelPad, 24),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Non-intrusive inline strip shown during quiet background library refreshes
/// or while browsing an offline cached snapshot.
class _LibrarySyncStrip extends StatelessWidget {
  const _LibrarySyncStrip({
    required this.isSyncing,
    required this.syncedCount,
    required this.expectedTotal,
    required this.cachedCount,
    required this.visibleCount,
  });

  final bool isSyncing;
  final int syncedCount;
  final int? expectedTotal;
  final int cachedCount;
  final int visibleCount;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final showProgress =
        isSyncing &&
        expectedTotal != null &&
        expectedTotal! > GamesPage.maxPageSize;
    final label = isSyncing
        ? showProgress
              ? l10n.librarySyncingProgress(
                  _formatCount(syncedCount),
                  _formatCount(expectedTotal!),
                )
              : l10n.librarySyncingLabel
        : l10n.libraryOfflineSnapshot;
    final countLabel = cachedCount == 1
        ? l10n.libraryCachedSingle
        : l10n.libraryCachedFilteredCount(
            _formatCount(visibleCount),
            _formatCount(cachedCount),
          );

    return Semantics(
      liveRegion: isSyncing,
      container: true,
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: palette.surfaceOverlay,
            borderRadius: BorderRadius.circular(palette.radiusControl),
            border: Border.all(
              color: isSyncing
                  ? (palette.isHighContrast
                        ? palette.accentAlt
                        : palette.accentAlt.withValues(alpha: 0.35))
                  : (palette.isHighContrast
                        ? palette.borderStrong
                        : palette.border),
              width: palette.isHighContrast ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: isSyncing
                    ? SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.75,
                          color: palette.accentAlt,
                        ),
                      )
                    : Icon(
                        Icons.cloud_off_rounded,
                        size: 14,
                        color: palette.fgMuted,
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.fgMuted, fontSize: 12),
                ),
              ),
              if (cachedCount > 0) ...[
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: Text(
                    isSyncing && expectedTotal == null
                        ? l10n.libraryCachedCount(_formatCount(cachedCount))
                        : countLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CaskadeTheme.monoBadgeStyle.copyWith(
                      color: palette.fgSubtle,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lightweight token-styled placeholder card shown briefly while a virtualised
/// library page loads from the local SQLite cache.
class _GameListCardSkeleton extends StatelessWidget {
  const _GameListCardSkeleton();

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final titleRowHeight = textScaler
        .scale(15 * 1.45)
        .ceilToDouble()
        .clamp(kMinInteractiveDimension, double.infinity);
    final subtitleHeight = textScaler
        .scale(12 * 1.45)
        .ceilToDouble()
        .clamp(18.0, double.infinity);
    final actionRowHeight = textScaler
        .scale(14 * 1.45 + 16)
        .ceilToDouble()
        .clamp(48.0, double.infinity);
    final blockColor = palette.surfaceOverlay;
    return Material(
      color: palette.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.radiusPanel),
        side: BorderSide(color: palette.border),
      ),
      child: Padding(
        padding: EdgeInsets.all(palette.cardPadding),
        child: Row(
          children: [
            Container(
              width: palette.isCompact ? 54 : 60,
              height: palette.isCompact ? 68 : 76,
              decoration: BoxDecoration(
                color: blockColor,
                borderRadius: BorderRadius.circular(palette.radiusCard),
              ),
            ),
            SizedBox(width: palette.isCompact ? 10 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: titleRowHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 15,
                        width: 160,
                        decoration: BoxDecoration(
                          color: blockColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: subtitleHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 12,
                        width: 120,
                        decoration: BoxDecoration(
                          color: blockColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: palette.isCompact ? 6 : 8),
                  SizedBox(
                    height: actionRowHeight,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 24,
                        width: 84,
                        decoration: BoxDecoration(
                          color: blockColor,
                          borderRadius: BorderRadius.circular(
                            palette.radiusControl,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatCount(int value) {
  final raw = value.toString();
  if (raw.length <= 3) return raw;
  final buffer = StringBuffer();
  final firstGroup = raw.length % 3;
  var index = 0;
  if (firstGroup > 0) {
    buffer.write(raw.substring(0, firstGroup));
    index = firstGroup;
  }
  while (index < raw.length) {
    if (buffer.isNotEmpty) buffer.write(',');
    buffer.write(raw.substring(index, index + 3));
    index += 3;
  }
  return buffer.toString();
}
