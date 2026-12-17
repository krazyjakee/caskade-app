import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/thumbnail_cache.dart';
import '../l10n/l10n.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../platform/network_monitor.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/game_cover.dart';
import '../widgets/hud_panel.dart';
import '../widgets/launch_wait_banner.dart';
import '../widgets/power_action_sheet.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/status_badge.dart';
import '../widgets/stop_game_dialog.dart';

/// Home / Now Playing tab showing the connected Caskade instance, its active
/// game or Continue Playing hero, quick controls, and Recently Played shelf.
class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({
    required this.controller,
    required this.onOpenRemote,
    required this.onOpenDevices,
    super.key,
  });

  final CompanionController controller;
  final VoidCallback onOpenRemote;
  final VoidCallback onOpenDevices;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final instance = controller.activeInstance;
    if (instance == null) {
      if (controller.isInitializing) {
        return Center(child: Text(l10n.homeConnecting));
      }
      final failed = controller.startupFailed;
      return _EmptyHome(
        title: failed ? l10n.homeStartupFailure : l10n.homeEmptyTitle,
        body: failed ? l10n.homeStartupHint : l10n.homeEmptyBody,
        icon: failed ? Icons.link_off_rounded : Icons.devices_other_rounded,
        action: failed ? l10n.actionTryAgain : l10n.homePairDeviceButton,
        actionIcon: failed ? Icons.refresh_rounded : Icons.link_rounded,
        onPressed: failed ? controller.retryConnection : onOpenDevices,
      );
    }

    final pendingLaunch = controller.activePendingLaunch;
    final launchingGame = controller.launchingGame;
    final running = instance.link.isReachable ? controller.runningGame : null;
    final recent = controller.recentlyPlayed;
    final heroGame =
        launchingGame ?? running ?? (recent.isNotEmpty ? recent.first : null);
    final isHeroStarting =
        pendingLaunch != null &&
        heroGame != null &&
        pendingLaunch.gameId == heroGame.id;
    final isHeroRunning =
        !isHeroStarting &&
        running != null &&
        heroGame != null &&
        running.id == heroGame.id;
    final isHeroStopping =
        isHeroRunning && controller.isStoppingOnActiveInstance;
    final canStartNew =
        instance.link.isReachable &&
        !controller.isLaunching &&
        !controller.isStoppingGame;
    final shelfGames = recent
        .where((g) => g.id != heroGame?.id)
        .take(6)
        .toList();

    final isWakingInstance = controller.isWaking(instance.id);
    final textScaler = MediaQuery.textScalerOf(context);
    final stackRowButtons = textScaler.scale(14) >= 18;
    final shelfCardHeight = math.max(
      palette.isCompact ? 128.0 : 138.0,
      palette.cardPadding * 2 +
          textScaler.scale(14 * 1.45 + 12 * 1.45 + 14 * 1.45) +
          52.0,
    );
    final shelfCardWidth = math.max(186.0, textScaler.scale(128.0));

    final heroCard = heroGame == null
        ? null
        : _HeroCard(
            instance: instance,
            game: heroGame,
            thumbnailCache: controller.thumbnailCache,
            isRunning: isHeroRunning,
            isStarting: isHeroStarting,
            awaitingHostConfirmation:
                pendingLaunch?.awaitingHostConfirmation ?? false,
            isStopping: isHeroStopping,
            canLaunch: canStartNew && heroGame.status.canPlay,
            onPlay: () => controller.launchGame(heroGame.id),
            onStop: () => _confirmStop(context, heroGame.title, instance.name),
            onOpenRemote: onOpenRemote,
          );

    final syncButton = OutlinedButton.icon(
      onPressed: instance.link.isReachable
          ? () => controller.syncNow(instance.id)
          : null,
      icon: const ExcludeSemantics(child: Icon(Icons.sync_rounded, size: 18)),
      label: Text(l10n.actionSyncNow),
    );
    final openRemoteButton = OutlinedButton.icon(
      onPressed: instance.link.isReachable ? onOpenRemote : null,
      icon: const ExcludeSemantics(
        child: Icon(Icons.gamepad_outlined, size: 18),
      ),
      label: Text(l10n.homeOpenRemote),
    );

    final controlsPanel = HudPanel(
      padding: EdgeInsets.symmetric(
        horizontal: palette.isCompact ? 12 : 14,
        vertical: palette.isCompact ? 8 : 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.homeInstanceControlsHeading,
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.fgMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.homeConsoleModeTitle,
              style: TextStyle(
                color: palette.fg,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              instance.consoleMode
                  ? l10n.homeConsoleModeActiveSubtitle(instance.name)
                  : l10n.homeConsoleModeDesktopSubtitle(instance.name),
              style: TextStyle(color: palette.fgMuted, fontSize: 12),
            ),
            value: instance.consoleMode,
            onChanged: instance.link.isReachable
                ? (enabled) => controller.setConsoleMode(enabled)
                : null,
          ),
          if (controller.activeSessionControlsAvailable) ...[
            const Divider(height: 16),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.homeActiveSessionControlsTitle,
                style: TextStyle(
                  color: palette.fg,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                controller.activeSessionControlsEnabled &&
                        controller.activeSessionPermissionDenied
                    ? l10n.homeActiveSessionPermissionDenied
                    : l10n.homeActiveSessionSubtitle,
                style: TextStyle(
                  color:
                      controller.activeSessionControlsEnabled &&
                          controller.activeSessionPermissionDenied
                      ? palette.warning
                      : palette.fgMuted,
                  fontSize: 12,
                ),
              ),
              value: controller.activeSessionControlsEnabled,
              onChanged: (enabled) =>
                  controller.setActiveSessionControlsEnabled(enabled),
            ),
          ],
          const Divider(height: 16),
          if (stackRowButtons)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                syncButton,
                const SizedBox(height: 8),
                openRemoteButton,
              ],
            )
          else
            Row(
              children: [
                Expanded(child: syncButton),
                const SizedBox(width: 10),
                Expanded(child: openRemoteButton),
              ],
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final basePad = palette.screenPadding;
        final horizontalPad = CaskadeBreakpoints.centeredHorizontalPadding(
          availableWidth: constraints.maxWidth,
          maxWidth: CaskadeBreakpoints.maxContentWidth,
          minPadding: basePad.left,
        );
        final innerWidth = (constraints.maxWidth - horizontalPad * 2).clamp(
          0.0,
          CaskadeBreakpoints.maxContentWidth,
        );
        final useTwoColumnHero =
            instance.link.isReachable &&
            heroCard != null &&
            innerWidth >= CaskadeBreakpoints.homeTwoColumn;
        final useGridShelf = innerWidth >= CaskadeBreakpoints.homeGridShelf;

        return ListView(
          key: CaskadeScrollKeys.homeList,
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            basePad.top,
            horizontalPad,
            basePad.bottom,
          ),
          children: [
            _InstanceBanner(
              instance: instance,
              isDemoMode: controller.isDemoMode,
              isWaking: isWakingInstance,
              wakingElapsed: isWakingInstance ? controller.wakingElapsed : null,
              onOpenDevices: onOpenDevices,
              onRetry:
                  controller.currentNetworkKind == NetworkInterfaceKind.none
                  ? null
                  : controller.retryConnection,
              onWake:
                  !isWakingInstance &&
                      instance.canWake &&
                      instance.link == LinkQuality.offline
                  ? () => controller.wakeInstance(instance.id)
                  : null,
              onCancelWake: isWakingInstance
                  ? () => controller.cancelWake(instance.id)
                  : null,
              onPower:
                  !isWakingInstance &&
                      instance.canPowerControl &&
                      !controller.isSendingPowerAction(instance.id)
                  ? () => _openPowerSheet(context, instance)
                  : null,
            ),
            if (pendingLaunch != null) ...[
              SizedBox(height: palette.listItemSpacing),
              LaunchWaitBanner(pendingLaunch: pendingLaunch),
            ],
            SizedBox(height: palette.sectionSpacing),
            if (useTwoColumnHero)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: heroCard),
                  SizedBox(width: palette.sectionSpacing),
                  Expanded(flex: 5, child: controlsPanel),
                ],
              )
            else ...[
              if (heroCard != null) ...[
                heroCard,
                SizedBox(height: palette.sectionSpacing),
              ],
              if (instance.link.isReachable) controlsPanel,
            ],
            if (shelfGames.isNotEmpty) ...[
              SizedBox(height: palette.isCompact ? 16 : 22),
              Semantics(
                header: true,
                child: Text(
                  l10n.homeRecentlyPlayedShelf,
                  style: TextStyle(
                    fontFamily: CaskadeTokens.fontDisplay,
                    color: palette.fg,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(height: palette.listItemSpacing),
              if (useGridShelf)
                _ResponsiveShelfGrid(
                  games: shelfGames,
                  innerWidth: innerWidth,
                  spacing: palette.listItemSpacing,
                  cardHeight: shelfCardHeight,
                  canLaunchGame: (game) => canStartNew && game.status.canPlay,
                  onPlay: (game) => controller.launchGame(game.id),
                )
              else
                SizedBox(
                  height: shelfCardHeight,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: shelfGames.length,
                    separatorBuilder: (_, _) =>
                        SizedBox(width: palette.listItemSpacing),
                    itemBuilder: (context, index) {
                      final game = shelfGames[index];
                      return _ShelfCard(
                        game: game,
                        width: shelfCardWidth,
                        canLaunch: canStartNew && game.status.canPlay,
                        onPlay: () => controller.launchGame(game.id),
                      );
                    },
                  ),
                ),
            ],
          ],
        );
      },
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
      await controller.stopRunningGame();
    }
  }

  Future<void> _openPowerSheet(
    BuildContext context,
    PairedInstance instance,
  ) async {
    await showPowerActionSheet(
      context,
      instance: instance,
      onSelectAction: (action) =>
          controller.sendPowerAction(instance.id, action),
    );
  }
}

class _InstanceBanner extends StatelessWidget {
  const _InstanceBanner({
    required this.instance,
    required this.isDemoMode,
    required this.isWaking,
    required this.onOpenDevices,
    required this.onRetry,
    this.wakingElapsed,
    this.onWake,
    this.onCancelWake,
    this.onPower,
  });

  final PairedInstance instance;
  final bool isDemoMode;
  final bool isWaking;
  final Duration? wakingElapsed;
  final VoidCallback onOpenDevices;
  final VoidCallback? onRetry;
  final VoidCallback? onWake;
  final VoidCallback? onCancelWake;
  final VoidCallback? onPower;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final stackTight = MediaQuery.textScalerOf(context).scale(14) >= 19;

    final statusControl = isWaking
        ? WakingStatusBadge(elapsed: wakingElapsed ?? Duration.zero)
        : Semantics(
            container: true,
            button: true,
            label: l10n.homeConnectionStatusButtonSemantics(
              instance.link.localizedLabel(l10n),
            ),
            excludeSemantics: true,
            onTap: onOpenDevices,
            child: InkWell(
              onTap: onOpenDevices,
              borderRadius: BorderRadius.circular(palette.radiusControl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: kMinInteractiveDimension,
                  minHeight: kMinInteractiveDimension,
                ),
                child: Align(
                  alignment: Alignment.center,
                  widthFactor: 1.0,
                  heightFactor: 1.0,
                  child: LinkStatusBadge(link: instance.link),
                ),
              ),
            ),
          );

    return HudPanel(
      highlighted: isWaking,
      padding: EdgeInsets.symmetric(
        horizontal: palette.isCompact ? 12 : 14,
        vertical: palette.isCompact ? 10 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: palette.surfaceOverlay,
                    borderRadius: BorderRadius.circular(palette.radiusInput),
                    border: Border.all(
                      color: palette.borderStrong,
                      width: palette.isHighContrast ? 1.5 : 1.0,
                    ),
                  ),
                  child: Icon(
                    _iconForKind(instance.kind),
                    color: palette.accentAlt,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          instance.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.fg,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (isDemoMode)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.isHighContrast
                                  ? palette.surfaceOverlay
                                  : palette.accent.withValues(
                                      alpha: palette.isDark ? 0.2 : 0.14,
                                    ),
                              borderRadius: BorderRadius.circular(4),
                              border: palette.isHighContrast
                                  ? Border.all(
                                      color: palette.isDark
                                          ? palette.accentAlt
                                          : palette.accent,
                                    )
                                  : null,
                            ),
                            child: Text(
                              l10n.homeDemoBadge,
                              style: TextStyle(
                                fontFamily: CaskadeTokens.fontMono,
                                color: palette.isDark
                                    ? palette.accentAlt
                                    : palette.accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (instance.link.isReachable) ...[
                      const SizedBox(height: 3),
                      Text(
                        l10n.homeSignedInSubtitle(
                          instance.os.label,
                          instance.activeAccount,
                        ),
                        style: TextStyle(color: palette.fgMuted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              if (!stackTight) ...[const SizedBox(width: 8), statusControl],
            ],
          ),
          if (stackTight) ...[
            const SizedBox(height: 6),
            Align(alignment: Alignment.centerLeft, child: statusControl),
          ],
          if (isWaking) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              container: true,
              child: stackTight
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            ExcludeSemantics(
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: palette.accentAlt,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                l10n.homeWaitingForLan(instance.name),
                                style: TextStyle(
                                  color: palette.fgMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: onCancelWake,
                          child: Text(l10n.actionCancel),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        ExcludeSemantics(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: palette.accentAlt,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.homeWaitingForLan(instance.name),
                            style: TextStyle(
                              color: palette.fgMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: onCancelWake,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          child: Text(l10n.actionCancel),
                        ),
                      ],
                    ),
            ),
          ] else if (instance.link == LinkQuality.offline) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                onRetry == null
                    ? l10n.homeNoNetwork
                    : l10n.homeOfflineHint(instance.name),
                style: TextStyle(
                  color: palette.fgMuted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const ExcludeSemantics(
                      child: Icon(Icons.refresh_rounded, size: 18),
                    ),
                    label: Text(l10n.actionTryAgain),
                  ),
                  if (onWake != null)
                    OutlinedButton.icon(
                      onPressed: onWake,
                      icon: const ExcludeSemantics(
                        child: Icon(Icons.power_settings_new_rounded, size: 16),
                      ),
                      label: Text(l10n.actionWake),
                    ),
                ],
              ),
            ],
          ] else if (onPower != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: stackTight ? Alignment.center : Alignment.centerLeft,
              child: SizedBox(
                width: stackTight ? double.infinity : null,
                child: Semantics(
                  container: true,
                  label: l10n.powerButtonSemantics(instance.name),
                  button: true,
                  excludeSemantics: true,
                  onTap: onPower,
                  child: OutlinedButton.icon(
                    onPressed: onPower,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(kMinInteractiveDimension, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const ExcludeSemantics(
                      child: Icon(Icons.power_settings_new_rounded, size: 16),
                    ),
                    label: Text(l10n.actionPowerPrompt),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.instance,
    required this.game,
    required this.isRunning,
    required this.isStarting,
    required this.awaitingHostConfirmation,
    required this.isStopping,
    required this.canLaunch,
    required this.onPlay,
    required this.onStop,
    required this.onOpenRemote,
    this.thumbnailCache,
  });

  final PairedInstance instance;
  final GameSummary game;
  final ThumbnailDiskCache? thumbnailCache;
  final bool isRunning;
  final bool isStarting;
  final bool awaitingHostConfirmation;
  final bool isStopping;
  final bool canLaunch;
  final VoidCallback onPlay;
  final VoidCallback onStop;
  final VoidCallback onOpenRemote;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final eyebrow = isStarting
        ? l10n.homeEyebrowStarting
        : isStopping
        ? l10n.homeEyebrowStopping
        : isRunning
        ? l10n.homeEyebrowNowPlaying
        : l10n.homeEyebrowContinuePlaying;
    final eyebrowColor = isStarting
        ? (awaitingHostConfirmation ? palette.warning : palette.accentAlt)
        : isStopping
        ? palette.danger
        : isRunning
        ? palette.accentAlt
        : palette.fgMuted;

    final stackActions = MediaQuery.textScalerOf(context).scale(14) >= 19;

    final Widget heroActions;
    if (isStarting) {
      heroActions = SizedBox(
        width: double.infinity,
        child: Semantics(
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
                  color: awaitingHostConfirmation
                      ? palette.warning
                      : palette.accentAlt,
                ),
              ),
            ),
            label: Text(l10n.statusStarting),
          ),
        ),
      );
    } else if (isRunning) {
      final controlButton = FilledButton.icon(
        onPressed: isStopping ? null : onOpenRemote,
        icon: const ExcludeSemantics(
          child: Icon(Icons.gamepad_outlined, size: 18),
        ),
        label: Text(l10n.homeControlOnTv),
      );
      final stopButton = Semantics(
        container: true,
        label: isStopping
            ? l10n.statusStopping.replaceAll('…', '').trim()
            : l10n.semanticsStopGame(game.title),
        button: true,
        enabled: !isStopping,
        excludeSemantics: true,
        onTap: isStopping ? null : onStop,
        child: OutlinedButton.icon(
          onPressed: isStopping ? null : onStop,
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.danger,
            side: BorderSide(
              color: palette.isHighContrast
                  ? palette.danger
                  : palette.danger.withValues(alpha: 0.55),
              width: palette.isHighContrast ? 1.5 : 1.0,
            ),
          ),
          icon: isStopping
              ? ExcludeSemantics(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.danger,
                    ),
                  ),
                )
              : const ExcludeSemantics(
                  child: Icon(Icons.stop_rounded, size: 18),
                ),
          label: Text(
            isStopping ? l10n.statusStopping : l10n.actionStopConfirm,
          ),
        ),
      );
      heroActions = stackActions
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [controlButton, const SizedBox(height: 8), stopButton],
            )
          : Row(
              children: [
                Expanded(child: controlButton),
                const SizedBox(width: 10),
                stopButton,
              ],
            );
    } else {
      heroActions = SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: canLaunch ? onPlay : null,
          icon: const ExcludeSemantics(
            child: Icon(Icons.play_arrow_rounded, size: 20),
          ),
          label: Text(l10n.homePlayOnInstance(instance.name)),
        ),
      );
    }

    return HudPanel(
      highlighted: isRunning || isStarting,
      showCorners: true,
      padding: EdgeInsets.all(palette.isCompact ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GameHeroBanner(game: game, cache: thumbnailCache),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  eyebrow,
                  style: CaskadeTheme.hudLabelStyle.copyWith(
                    color: eyebrowColor,
                  ),
                ),
                if (isStarting)
                  StartingStatusBadge(
                    awaitingConfirmation: awaitingHostConfirmation,
                  )
                else if (isStopping)
                  const StoppingStatusBadge()
                else
                  GameStatusBadge(status: game.status),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text(
              game.title,
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.fg,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${game.platform} · ${game.source} · ${formatLocalizedGameDuration(game.playtime, l10n)}',
            style: TextStyle(color: palette.fgMuted, fontSize: 13),
          ),
          if (game.summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              game.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.fgMuted,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
          SizedBox(height: palette.sectionSpacing),
          heroActions,
        ],
      ),
    );
  }
}

class _ResponsiveShelfGrid extends StatelessWidget {
  const _ResponsiveShelfGrid({
    required this.games,
    required this.innerWidth,
    required this.spacing,
    required this.cardHeight,
    required this.canLaunchGame,
    required this.onPlay,
  });

  final List<GameSummary> games;
  final double innerWidth;
  final double spacing;
  final double cardHeight;
  final bool Function(GameSummary game) canLaunchGame;
  final void Function(GameSummary game) onPlay;

  @override
  Widget build(BuildContext context) {
    final columns = innerWidth >= 840 ? 3 : 2;
    final cardWidth = ((innerWidth - spacing * (columns - 1)) / columns).clamp(
      180.0,
      double.infinity,
    );

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (final game in games)
          _ShelfCard(
            game: game,
            width: cardWidth,
            height: cardHeight,
            canLaunch: canLaunchGame(game),
            onPlay: () => onPlay(game),
          ),
      ],
    );
  }
}

class _ShelfCard extends StatelessWidget {
  const _ShelfCard({
    required this.game,
    required this.canLaunch,
    required this.onPlay,
    this.width = 186,
    this.height,
  });

  final GameSummary game;
  final bool canLaunch;
  final VoidCallback onPlay;
  final double width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return SizedBox(
      width: width,
      height: height,
      child: HudPanel(
        padding: EdgeInsets.all(palette.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              game.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.fg,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${game.platform} · ${formatLocalizedGameDuration(game.playtime, l10n)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.fgMuted, fontSize: 12),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: Semantics(
                container: true,
                label: l10n.semanticsPlayGame(game.title),
                button: true,
                enabled: canLaunch,
                excludeSemantics: true,
                onTap: canLaunch ? onPlay : null,
                child: OutlinedButton.icon(
                  onPressed: canLaunch ? onPlay : null,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const ExcludeSemantics(
                    child: Icon(Icons.play_arrow_rounded, size: 16),
                  ),
                  label: Text(
                    l10n.actionPlay,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome({
    required this.title,
    required this.body,
    required this.icon,
    required this.action,
    required this.actionIcon,
    required this.onPressed,
  });

  final String title;
  final String body;
  final IconData icon;
  final String action;
  final IconData actionIcon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: HudPanel(
            showCorners: true,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Icon(icon, size: 40, color: palette.accentAlt),
                ),
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: CaskadeTokens.fontDisplay,
                      color: palette.fg,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.fgMuted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onPressed,
                  icon: ExcludeSemantics(child: Icon(actionIcon, size: 18)),
                  label: Text(action),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

IconData _iconForKind(DeviceKind kind) {
  return switch (kind) {
    DeviceKind.desktop => Icons.computer_rounded,
    DeviceKind.laptop => Icons.laptop_rounded,
    DeviceKind.handheld => Icons.sports_esports_rounded,
    DeviceKind.tv => Icons.tv_rounded,
  };
}
