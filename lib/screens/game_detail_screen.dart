import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/game_detail.dart';
import '../platform/moonlight_bridge.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import '../theme/nexus_backdrop.dart';
import '../widgets/game_cover.dart';
import '../widgets/hud_panel.dart';
import '../widgets/launch_wait_banner.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/status_badge.dart';
import '../widgets/stop_game_dialog.dart';
import '../widgets/stream_sheet.dart';

/// Full-screen game detail page mirroring Caskade's Game view essentials for
/// mobile: hero header with one-press Play/Stop & favourite toggle, release
/// picker, tags & age rating, playtime breakdown with recent sessions, and
/// read-only saves & achievements.
class GameDetailScreen extends StatelessWidget {
  const GameDetailScreen({
    required this.controller,
    required this.gameId,
    this.initialGame,
    this.moonlight,
    super.key,
  });

  final CompanionController controller;
  final String gameId;
  final GameSummary? initialGame;

  /// This phone's Moonlight, for streaming the game here; the platform's
  /// by default.
  final MoonlightBridge? moonlight;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final palette = CaskadePalette.of(context);
        final l10n = l10nOf(context);
        final game = controller.gameById(gameId) ?? initialGame;
        return NexusBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              title: Text(
                game?.title ?? l10n.gameDetailTitleFallback,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            body: LayoutBuilder(
              builder: (context, constraints) {
                final basePad = palette.screenPadding;
                final horizontalPad =
                    CaskadeBreakpoints.centeredHorizontalPadding(
                      availableWidth: constraints.maxWidth,
                      maxWidth: CaskadeBreakpoints.maxDetailPageWidth,
                      minPadding: basePad.left,
                    );
                return GameDetailView(
                  controller: controller,
                  gameId: gameId,
                  initialGame: initialGame,
                  moonlight: moonlight,
                  padding: EdgeInsets.fromLTRB(
                    horizontalPad,
                    basePad.top,
                    horizontalPad,
                    basePad.bottom,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Reusable game detail content view that can be hosted inside
/// [GameDetailScreen] on phones or embedded directly inside a tablet
/// split-layout Quick Look panel.
class GameDetailView extends StatefulWidget {
  const GameDetailView({
    required this.controller,
    required this.gameId,
    this.initialGame,
    this.padding,
    this.moonlight,
    super.key,
  });

  final CompanionController controller;
  final String gameId;
  final GameSummary? initialGame;
  final EdgeInsetsGeometry? padding;

  /// This phone's Moonlight, for streaming the game here; the platform's
  /// by default.
  final MoonlightBridge? moonlight;

  @override
  State<GameDetailView> createState() => _GameDetailViewState();
}

class _GameDetailViewState extends State<GameDetailView> {
  GameDetails? _details;
  String? _selectedReleaseId;
  String? _loadedInstanceId;
  bool _loadingDetails = true;
  int _loadSeq = 0;
  late MoonlightBridge _moonlight =
      widget.moonlight ?? createDefaultMoonlightBridge();

  @override
  void initState() {
    super.initState();
    _seedFallbackAndLoad();
  }

  @override
  void didUpdateWidget(covariant GameDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moonlight != widget.moonlight) {
      _moonlight = widget.moonlight ?? createDefaultMoonlightBridge();
    }
    if (oldWidget.gameId != widget.gameId ||
        oldWidget.controller != widget.controller) {
      _selectedReleaseId = null;
      _seedFallbackAndLoad();
    }
  }

  void _seedFallbackAndLoad() {
    final summary =
        widget.controller.gameById(widget.gameId) ?? widget.initialGame;
    _details = summary != null
        ? GameDetails.fallbackFromSummary(summary)
        : GameDetails(gameId: widget.gameId, isFallback: true);
    _selectedReleaseId ??= _details?.preferredRelease?.id;
    _loadedInstanceId = widget.controller.activeInstance?.id;
    _loadingDetails = true;
    unawaited(_loadDetails());
  }

  Future<void> _loadDetails() async {
    final token = ++_loadSeq;
    final loaded = await widget.controller.loadGameDetails(widget.gameId);
    if (!mounted || token != _loadSeq) return;
    setState(() {
      _details = loaded;
      _loadingDetails = false;
      _loadedInstanceId = widget.controller.activeInstance?.id;
      final existing = loaded.releaseById(_selectedReleaseId);
      _selectedReleaseId = existing?.id ?? loaded.preferredRelease?.id;
    });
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

  /// Streams [game] to this phone: straight into Moonlight where it can be
  /// opened and is installed, otherwise through the setup steps.
  Future<void> _stream(PairedInstance instance, GameSummary game) async {
    final moonlight = _moonlight;
    if (moonlight.canOpenMoonlight && await moonlight.isInstalled() == true) {
      if (!mounted) return;
      await startStream(
        context,
        moonlight: moonlight,
        instance: instance,
        game: game,
      );
      return;
    }
    if (!mounted) return;
    await _setUpStream(instance, game);
  }

  Future<void> _setUpStream(PairedInstance instance, GameSummary game) {
    return showStreamSheet(
      context,
      moonlight: _moonlight,
      instance: instance,
      game: game,
      pairStream: widget.controller.pairStream,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final palette = CaskadePalette.of(context);
        final l10n = l10nOf(context);
        final controller = widget.controller;
        final instance = controller.activeInstance;

        if (!_loadingDetails &&
            instance?.id != _loadedInstanceId &&
            instance != null &&
            instance.link.isReachable) {
          _loadedInstanceId = instance.id;
          unawaited(_loadDetails());
        }

        final game = controller.gameById(widget.gameId) ?? widget.initialGame;
        if (game == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                l10n.gameDetailUnavailable,
                style: TextStyle(color: palette.fgMuted, fontSize: 14),
              ),
            ),
          );
        }

        final details = _details ?? GameDetails.fallbackFromSummary(game);
        final selectedRelease =
            details.releaseById(_selectedReleaseId) ?? details.preferredRelease;
        final pendingLaunch = controller.activePendingLaunch;
        final isRunning = instance?.runningGameId == game.id;
        final isStarting = controller.isLaunchingGame(game.id);
        final isStopping = controller.isStoppingGameById(game.id);
        final awaitingConfirmation =
            isStarting && (pendingLaunch?.awaitingHostConfirmation ?? false);
        final selectedCanPlay = selectedRelease?.canPlay ?? game.status.canPlay;
        final canLaunch =
            instance != null &&
            instance.link.isReachable &&
            selectedCanPlay &&
            !controller.isLaunching &&
            !controller.isStoppingGame;
        final canStream =
            instance != null &&
            instance.link.isReachable &&
            instance.hostsStreams &&
            game.canStream &&
            !isStarting &&
            !isStopping;

        final effectiveTags = _mergeTags(details.tags, game.genres);
        final effectiveTotalPlaytime = details.totalPlaytime > Duration.zero
            ? details.totalPlaytime
            : game.playtime;

        return ListView(
          padding: widget.padding ?? palette.screenPadding,
          children: [
            _HeroHeaderPanel(
              game: game,
              details: details,
              instance: instance,
              selectedRelease: selectedRelease,
              isLoadingDetails: _loadingDetails,
              isRunning: isRunning,
              isStarting: isStarting,
              isStopping: isStopping,
              awaitingConfirmation: awaitingConfirmation,
              canLaunch: canLaunch,
              canStream: canStream,
              opensMoonlight: _moonlight.canOpenMoonlight,
              pendingLaunch: isStarting ? pendingLaunch : null,
              controller: controller,
              onPlay: () {
                unawaited(
                  controller.launchGame(
                    game.id,
                    releaseId: selectedRelease?.id,
                  ),
                );
              },
              onStop: () {
                unawaited(
                  _confirmStop(
                    context,
                    game.title,
                    instance?.name ?? l10n.fallbackYourComputer,
                  ),
                );
              },
              onToggleFavourite: () {
                unawaited(controller.toggleFavourite(game.id));
              },
              onStream: () {
                if (instance != null) unawaited(_stream(instance, game));
              },
              onSetUpStream: () {
                if (instance != null) unawaited(_setUpStream(instance, game));
              },
            ),
            if (details.releases.isNotEmpty) ...[
              SizedBox(height: palette.sectionSpacing),
              _ReleasesPanel(
                releases: details.releases,
                selectedReleaseId: selectedRelease?.id,
                instanceName: instance?.name,
                onSelectRelease: (releaseId) {
                  setState(() => _selectedReleaseId = releaseId);
                },
              ),
            ],
            if (game.summary.isNotEmpty || effectiveTags.isNotEmpty) ...[
              SizedBox(height: palette.sectionSpacing),
              _AboutAndTagsPanel(summary: game.summary, tags: effectiveTags),
            ],
            SizedBox(height: palette.sectionSpacing),
            _PlaytimePanel(
              totalPlaytime: effectiveTotalPlaytime,
              sources: details.playtimeSources,
              recentSessions: details.recentSessions,
            ),
            SizedBox(height: palette.sectionSpacing),
            _SavesAndAchievementsPanel(
              saves: details.saves,
              achievements: details.achievements,
              isFallback: details.isFallback && !_loadingDetails,
            ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }
}

class _HeroHeaderPanel extends StatelessWidget {
  const _HeroHeaderPanel({
    required this.game,
    required this.details,
    required this.instance,
    required this.selectedRelease,
    required this.isLoadingDetails,
    required this.isRunning,
    required this.isStarting,
    required this.isStopping,
    required this.awaitingConfirmation,
    required this.canLaunch,
    required this.canStream,
    required this.opensMoonlight,
    required this.pendingLaunch,
    required this.controller,
    required this.onPlay,
    required this.onStop,
    required this.onToggleFavourite,
    required this.onStream,
    required this.onSetUpStream,
  });

  final GameSummary game;
  final GameDetails details;
  final PairedInstance? instance;
  final GameRelease? selectedRelease;
  final bool isLoadingDetails;
  final bool isRunning;
  final bool isStarting;
  final bool isStopping;
  final bool awaitingConfirmation;
  final bool canLaunch;

  /// Whether the game can be streamed from the instance to this phone.
  final bool canStream;

  /// Whether Stream opens Moonlight directly, so the setup steps get a
  /// button of their own.
  final bool opensMoonlight;
  final PendingLaunch? pendingLaunch;
  final CompanionController controller;
  final VoidCallback onPlay;
  final VoidCallback onStop;
  final VoidCallback onToggleFavourite;
  final VoidCallback onStream;
  final VoidCallback onSetUpStream;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final activeStatus = selectedRelease?.status ?? game.status;
    final subtitleParts = <String>[
      selectedRelease?.platform ?? game.platform,
      selectedRelease?.store ?? game.source,
      if (game.releaseYear != null) '${game.releaseYear}',
    ];

    return HudPanel(
      highlighted: isRunning || isStarting,
      showCorners: true,
      padding: EdgeInsets.all(palette.isCompact ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GameHeroBanner(
            game: game,
            cache: controller.thumbnailCache,
            height: palette.isCompact ? 124 : 144,
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GameCoverArt(
                game: game,
                cache: controller.thumbnailCache,
                width: palette.isCompact ? 54 : 60,
                height: palette.isCompact ? 70 : 78,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        game.title,
                        style: TextStyle(
                          fontFamily: CaskadeTokens.fontDisplay,
                          color: palette.fg,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitleParts.join(' · '),
                      style: TextStyle(color: palette.fgMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (isStarting)
                          StartingStatusBadge(
                            awaitingConfirmation: awaitingConfirmation,
                          )
                        else if (isStopping)
                          const StoppingStatusBadge()
                        else if (isRunning)
                          _MetaPill(
                            color: palette.accentAlt,
                            icon: Icons.play_circle_outline_rounded,
                            label: l10n.statusRunningNow,
                          )
                        else
                          GameStatusBadge(status: activeStatus),
                        if (details.ageRating != null &&
                            details.ageRating!.isNotEmpty)
                          _MetaPill(
                            color: palette.fgMuted,
                            icon: Icons.verified_user_outlined,
                            label: details.ageRating!,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (pendingLaunch != null) ...[
            const SizedBox(height: 12),
            LaunchWaitBanner(pendingLaunch: pendingLaunch!),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: isStarting
                    ? Semantics(
                        container: true,
                        label: l10n.statusStarting.replaceAll('…', '').trim(),
                        button: true,
                        enabled: false,
                        excludeSemantics: true,
                        child: FilledButton.icon(
                          onPressed: null,
                          icon: ExcludeSemantics(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: awaitingConfirmation
                                    ? palette.warning
                                    : palette.accentAlt,
                              ),
                            ),
                          ),
                          label: Text(l10n.statusStarting),
                        ),
                      )
                    : isStopping
                    ? Semantics(
                        container: true,
                        label: l10n.statusStopping.replaceAll('…', '').trim(),
                        button: true,
                        enabled: false,
                        excludeSemantics: true,
                        child: OutlinedButton.icon(
                          onPressed: null,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.danger,
                            side: BorderSide(
                              color: palette.isHighContrast
                                  ? palette.danger
                                  : palette.danger.withValues(alpha: 0.55),
                              width: palette.isHighContrast ? 1.5 : 1.0,
                            ),
                          ),
                          icon: ExcludeSemantics(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: palette.danger,
                              ),
                            ),
                          ),
                          label: Text(l10n.statusStopping),
                        ),
                      )
                    : isRunning
                    ? Semantics(
                        container: true,
                        label: l10n.semanticsStopGame(game.title),
                        button: true,
                        enabled: true,
                        excludeSemantics: true,
                        onTap: onStop,
                        child: OutlinedButton.icon(
                          onPressed: onStop,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.danger,
                            side: BorderSide(
                              color: palette.isHighContrast
                                  ? palette.danger
                                  : palette.danger.withValues(alpha: 0.55),
                              width: palette.isHighContrast ? 1.5 : 1.0,
                            ),
                          ),
                          icon: const ExcludeSemantics(
                            child: Icon(Icons.stop_rounded, size: 18),
                          ),
                          label: Text(l10n.actionStopConfirm),
                        ),
                      )
                    : FilledButton.icon(
                        onPressed: canLaunch ? onPlay : null,
                        icon: const ExcludeSemantics(
                          child: Icon(Icons.play_arrow_rounded, size: 20),
                        ),
                        label: Text(
                          instance != null
                              ? l10n.homePlayOnInstance(instance!.name)
                              : l10n.actionPlay,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Semantics(
                toggled: game.favourite,
                child: IconButton.outlined(
                  tooltip: game.favourite
                      ? l10n.tooltipRemoveFromFavourites
                      : l10n.tooltipAddToFavourites,
                  constraints: const BoxConstraints(
                    minWidth: kMinInteractiveDimension,
                    minHeight: kMinInteractiveDimension,
                  ),
                  onPressed: onToggleFavourite,
                  icon: Icon(
                    game.favourite
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: game.favourite ? palette.warning : palette.fgMuted,
                  ),
                ),
              ),
            ],
          ),
          if (canStream) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onStream,
              icon: const ExcludeSemantics(
                child: Icon(Icons.cast_rounded, size: 18),
              ),
              label: Text(l10n.streamToPhone),
            ),
            if (opensMoonlight)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(
                  container: true,
                  button: true,
                  label: l10n.streamSetUpSemantics,
                  excludeSemantics: true,
                  onTap: onSetUpStream,
                  child: TextButton(
                    onPressed: onSetUpStream,
                    child: Text(l10n.streamSetUpPrompt),
                  ),
                ),
              ),
          ],
          if (!isRunning &&
              !isStarting &&
              !isStopping &&
              details.releases.length > 1 &&
              selectedRelease != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.rocket_launch_outlined,
                    size: 14,
                    color: palette.fgSubtle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.gameDetailLaunchTarget(selectedRelease!.label),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.fgMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
          if (!isLoadingDetails && details.isFallback) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              container: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceOverlay,
                  borderRadius: BorderRadius.circular(palette.radiusControl),
                  border: Border.all(
                    color: palette.isHighContrast
                        ? palette.borderStrong
                        : palette.border,
                    width: palette.isHighContrast ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.cloud_off_rounded,
                        size: 14,
                        color: palette.fgMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        instance != null && !instance!.link.isReachable
                            ? l10n.gameDetailOfflineFallback(instance!.name)
                            : l10n.gameDetailCachedFallback,
                        style: TextStyle(color: palette.fgMuted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReleasesPanel extends StatelessWidget {
  const _ReleasesPanel({
    required this.releases,
    required this.selectedReleaseId,
    required this.instanceName,
    required this.onSelectRelease,
  });

  final List<GameRelease> releases;
  final String? selectedReleaseId;
  final String? instanceName;
  final ValueChanged<String> onSelectRelease;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final hasMultiple = releases.length > 1;

    return HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    hasMultiple
                        ? l10n.gameDetailReleasesHeading
                        : l10n.gameDetailInstallLaunchHeading,
                    style: CaskadeTheme.hudLabelStyle.copyWith(
                      color: palette.fgMuted,
                    ),
                  ),
                ),
                if (hasMultiple)
                  Text(
                    l10n.gameDetailReleasesCount(releases.length),
                    style: CaskadeTheme.monoBadgeStyle.copyWith(
                      color: palette.fgSubtle,
                    ),
                  ),
              ],
            ),
          ),
          if (hasMultiple) ...[
            const SizedBox(height: 4),
            Text(
              l10n.gameDetailChooseReleasePrompt(
                instanceName ?? l10n.fallbackYourComputer,
              ),
              style: TextStyle(color: palette.fgMuted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          if (!hasMultiple)
            _SingleReleaseSummary(release: releases.first)
          else
            Column(
              children: [
                for (var i = 0; i < releases.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _SelectableReleaseTile(
                    release: releases[i],
                    selected: releases[i].id == selectedReleaseId,
                    onTap: () => onSelectRelease(releases[i].id),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _SingleReleaseSummary extends StatelessWidget {
  const _SingleReleaseSummary({required this.release});

  final GameRelease release;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final sizeLabel = release.formattedInstallSize;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surfaceOverlay,
        borderRadius: BorderRadius.circular(palette.radiusCard),
        border: Border.all(
          color: palette.isHighContrast ? palette.borderStrong : palette.border,
          width: palette.isHighContrast ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  release.label,
                  style: TextStyle(
                    color: palette.fg,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                GameStatusBadge(status: release.status),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            [
              release.store,
              release.platform,
              ?sizeLabel,
              formatLocalizedGameDuration(release.playtime, l10n),
            ].join(' · '),
            style: TextStyle(color: palette.fgMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _SelectableReleaseTile extends StatelessWidget {
  const _SelectableReleaseTile({
    required this.release,
    required this.selected,
    required this.onTap,
  });

  final GameRelease release;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final sizeLabel = release.formattedInstallSize;
    final radius = BorderRadius.circular(palette.radiusCard);
    final selectedBorderColor = palette.isHighContrast
        ? (palette.isDark ? palette.accentAlt : palette.accent)
        : palette.accentAlt.withValues(alpha: 0.7);

    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      label: '${release.label}, ${release.status.localizedLabel(l10n)}',
      child: Material(
        key: ValueKey<String>('release-option-${release.id}'),
        color: selected
            ? (palette.isHighContrast
                  ? palette.surfaceHover
                  : palette.accent.withValues(
                      alpha: palette.isDark ? 0.14 : 0.10,
                    ))
            : palette.surfaceOverlay,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected
                ? selectedBorderColor
                : (palette.isHighContrast
                      ? palette.borderStrong
                      : palette.border),
            width: palette.isHighContrast ? (selected ? 2.0 : 1.5) : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: selected ? palette.accentAlt : palette.fgSubtle,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            release.label,
                            style: TextStyle(
                              color: palette.fg,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (release.isPreferred)
                            _MetaPill(
                              color: palette.accentAlt,
                              icon: Icons.bookmark_outline_rounded,
                              label: l10n.gameDetailPreferredBadge,
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          GameStatusBadge(status: release.status),
                          Text(
                            [
                              release.store,
                              release.platform,
                              ?sizeLabel,
                              formatLocalizedGameDuration(
                                release.playtime,
                                l10n,
                              ),
                            ].join(' · '),
                            style: TextStyle(
                              color: palette.fgMuted,
                              fontSize: 12,
                            ),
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
      ),
    );
  }
}

class _AboutAndTagsPanel extends StatelessWidget {
  const _AboutAndTagsPanel({required this.summary, required this.tags});

  final String summary;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.gameDetailAboutHeading,
              style: CaskadeTheme.hudLabelStyle.copyWith(
                color: palette.fgMuted,
              ),
            ),
          ),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              summary,
              style: TextStyle(color: palette.fg, fontSize: 14, height: 1.45),
            ),
          ],
          if (tags.isNotEmpty) ...[
            SizedBox(height: summary.isNotEmpty ? 12 : 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in tags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surfaceOverlay,
                      borderRadius: BorderRadius.circular(
                        palette.radiusControl,
                      ),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(color: palette.fgMuted, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PlaytimePanel extends StatelessWidget {
  const _PlaytimePanel({
    required this.totalPlaytime,
    required this.sources,
    required this.recentSessions,
  });

  final Duration totalPlaytime;
  final List<PlaytimeSource> sources;
  final List<RecentPlaySession> recentSessions;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final totalMs = totalPlaytime.inMilliseconds;
    final formattedTotal = formatLocalizedGameDuration(totalPlaytime, l10n);
    final barPalette = <Color>[
      palette.accentAlt,
      palette.accent,
      palette.statusEmulated,
      palette.statusInstalled,
    ];

    return HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.gameDetailPlaytimeHeading,
                    style: CaskadeTheme.hudLabelStyle.copyWith(
                      color: palette.fgMuted,
                    ),
                  ),
                ),
                Text(
                  formattedTotal,
                  style: CaskadeTheme.monoBadgeStyle.copyWith(
                    color: palette.fg,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (sources.isEmpty)
            Text(
              totalMs <= 0
                  ? l10n.gameDetailNoPlaytimeYet
                  : l10n.gameDetailTotalPlaytime(formattedTotal),
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            )
          else
            Column(
              children: [
                for (var i = 0; i < sources.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _PlaytimeSourceBar(
                    source: sources[i],
                    fraction: totalMs <= 0
                        ? 0.0
                        : (sources[i].playtime.inMilliseconds / totalMs).clamp(
                            0.0,
                            1.0,
                          ),
                    color: barPalette[i % barPalette.length],
                  ),
                ],
              ],
            ),
          if (recentSessions.isNotEmpty) ...[
            const Divider(height: 22),
            Text(
              l10n.gameDetailRecentSessionsHeading,
              style: TextStyle(
                color: palette.fg,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < recentSessions.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _RecentSessionRow(session: recentSessions[i]),
            ],
          ],
        ],
      ),
    );
  }
}

class _PlaytimeSourceBar extends StatelessWidget {
  const _PlaytimeSourceBar({
    required this.source,
    required this.fraction,
    required this.color,
  });

  final PlaytimeSource source;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  source.source,
                  style: TextStyle(
                    color: palette.fg,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatLocalizedGameDuration(
                  source.playtime,
                  l10n,
                  zeroLabel: l10n.playtimeZeroShort,
                ),
                style: CaskadeTheme.monoBadgeStyle.copyWith(
                  color: palette.fgMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(palette.radiusControl),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: palette.surfaceOverlay,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentSessionRow extends StatelessWidget {
  const _RecentSessionRow({required this.session});

  final RecentPlaySession session;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return MergeSemantics(
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.history_rounded,
              size: 16,
              color: palette.fgSubtle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${formatLocalizedRelativeDate(session.startedAt, l10n)} · ${session.deviceName}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.fgMuted, fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatLocalizedGameDuration(
              session.duration,
              l10n,
              zeroLabel: l10n.playtimeUnderOneMinute,
            ),
            style: CaskadeTheme.monoBadgeStyle.copyWith(color: palette.fg),
          ),
        ],
      ),
    );
  }
}

class _SavesAndAchievementsPanel extends StatelessWidget {
  const _SavesAndAchievementsPanel({
    required this.saves,
    required this.achievements,
    required this.isFallback,
  });

  final SaveSummary? saves;
  final AchievementSummary? achievements;
  final bool isFallback;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);

    return HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.gameDetailSavesAchievementsHeading,
                    style: CaskadeTheme.hudLabelStyle.copyWith(
                      color: palette.fgMuted,
                    ),
                  ),
                ),
                _MetaPill(
                  color: palette.fgMuted,
                  icon: Icons.visibility_outlined,
                  label: l10n.gameDetailReadOnlyBadge,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _SavesSubSection(saves: saves, isFallback: isFallback),
          const Divider(height: 22),
          _AchievementsSubSection(
            achievements: achievements,
            isFallback: isFallback,
          ),
        ],
      ),
    );
  }
}

class _SavesSubSection extends StatelessWidget {
  const _SavesSubSection({required this.saves, required this.isFallback});

  final SaveSummary? saves;
  final bool isFallback;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final summary = saves;
    if (summary == null) {
      return Row(
        children: [
          ExcludeSemantics(
            child: Icon(Icons.save_outlined, size: 18, color: palette.fgSubtle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isFallback
                  ? l10n.gameDetailSavesOfflinePrompt
                  : l10n.gameDetailSavesEmpty,
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            ),
          ),
        ],
      );
    }

    final slotLabel = l10n.gameDetailSaveSlotCount(summary.slotCount);
    final syncLabel = summary.lastSyncedAt != null
        ? l10n.gameDetailSyncedRelative(
            formatLocalizedRelativeTime(summary.lastSyncedAt!, l10n),
          )
        : l10n.gameDetailNotSyncedYet;
    final note = summary.readOnlyNote == SaveSummary.defaultReadOnlyNote
        ? l10n.gameDetailSavesReadOnlyNote
        : summary.readOnlyNote;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.save_outlined,
                      size: 18,
                      color: palette.accentAlt,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l10n.gameDetailSavesHeading,
                      style: TextStyle(
                        color: palette.fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                slotLabel,
                style: CaskadeTheme.monoBadgeStyle.copyWith(color: palette.fg),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${summary.locationLabel} · $syncLabel',
          style: TextStyle(color: palette.fgMuted, fontSize: 12),
        ),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(note, style: TextStyle(color: palette.fgSubtle, fontSize: 12)),
        ],
      ],
    );
  }
}

class _AchievementsSubSection extends StatelessWidget {
  const _AchievementsSubSection({
    required this.achievements,
    required this.isFallback,
  });

  final AchievementSummary? achievements;
  final bool isFallback;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final summary = achievements;
    if (summary == null) {
      return Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.emoji_events_outlined,
              size: 18,
              color: palette.fgSubtle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isFallback
                  ? l10n.gameDetailAchievementsOfflinePrompt
                  : l10n.gameDetailAchievementsEmpty,
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.emoji_events_outlined,
                      size: 18,
                      color: palette.warning,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l10n.gameDetailAchievementsHeading,
                      style: TextStyle(
                        color: palette.fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                l10n.gameDetailAchievementsUnlocked(
                  summary.unlocked,
                  summary.total,
                  summary.percentage,
                ),
                style: CaskadeTheme.monoBadgeStyle.copyWith(color: palette.fg),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(palette.radiusControl),
            child: LinearProgressIndicator(
              value: summary.progress,
              minHeight: 7,
              backgroundColor: palette.surfaceOverlay,
              valueColor: AlwaysStoppedAnimation<Color>(palette.warning),
            ),
          ),
        ),
        if (summary.recentUnlocked.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            l10n.gameDetailRecentlyUnlockedHeading,
            style: TextStyle(
              color: palette.fgMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final title in summary.recentUnlocked)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surfaceOverlay,
                    borderRadius: BorderRadius.circular(palette.radiusControl),
                    border: Border.all(
                      color: palette.isHighContrast
                          ? palette.borderStrong
                          : palette.border,
                      width: palette.isHighContrast ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.workspace_premium_outlined,
                          size: 13,
                          color: palette.warning,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: palette.fg, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: palette.isHighContrast
              ? palette.surfaceOverlay
              : color.withValues(alpha: palette.isDark ? 0.14 : 0.12),
          borderRadius: BorderRadius.circular(palette.radiusControl),
          border: Border.all(
            color: palette.isHighContrast
                ? color
                : color.withValues(alpha: palette.isDark ? 0.35 : 0.42),
            width: palette.isHighContrast ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 13, color: color)),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CaskadeTheme.monoBadgeStyle.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

List<String> _mergeTags(List<String> primaryTags, List<String> fallbackGenres) {
  final seen = <String>{};
  final merged = <String>[];
  for (final tag in [...primaryTags, ...fallbackGenres]) {
    final trimmed = tag.trim();
    if (trimmed.isEmpty) continue;
    final key = trimmed.toLowerCase();
    if (seen.add(key)) {
      merged.add(trimmed);
    }
  }
  return merged;
}
