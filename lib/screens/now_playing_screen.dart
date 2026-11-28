import 'package:material_ui/material_ui.dart';

import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/game_cover.dart';
import '../widgets/hud_panel.dart';
import '../widgets/launch_wait_banner.dart';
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
    final instance = controller.activeInstance;
    if (instance == null) {
      return _EmptyNoDevices(onOpenDevices: onOpenDevices);
    }

    final pendingLaunch = controller.activePendingLaunch;
    final launchingGame = controller.launchingGame;
    final running = controller.runningGame;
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
    final shelfCardHeight = palette.isCompact ? 128.0 : 138.0;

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

    final controlsPanel = HudPanel(
      padding: EdgeInsets.symmetric(
        horizontal: palette.isCompact ? 12 : 14,
        vertical: palette.isCompact ? 8 : 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Instance controls',
            style: TextStyle(
              fontFamily: CaskadeTokens.fontDisplay,
              color: palette.fgMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Console mode',
              style: TextStyle(
                color: palette.fg,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              instance.consoleMode
                  ? 'Fullscreen pad layout active on ${instance.name}'
                  : 'Desktop window layout active on ${instance.name}',
              style: TextStyle(color: palette.fgMuted, fontSize: 12),
            ),
            value: instance.consoleMode,
            onChanged: instance.link.isReachable
                ? (enabled) => controller.setConsoleMode(enabled)
                : null,
          ),
          const Divider(height: 16),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Active session controls',
              style: TextStyle(
                color: palette.fg,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              controller.activeSessionControlsEnabled &&
                      controller.activeSessionPermissionDenied
                  ? 'Notifications are turned off in system settings'
                  : 'Show ongoing notification or Live Activity while a game is running',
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
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: instance.link.isReachable
                      ? () => controller.syncNow(instance.id)
                      : null,
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('Sync now'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: instance.link.isReachable ? onOpenRemote : null,
                  icon: const Icon(Icons.gamepad_outlined, size: 18),
                  label: const Text('Open remote'),
                ),
              ),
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
            heroCard != null && innerWidth >= CaskadeBreakpoints.homeTwoColumn;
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
              onWake:
                  !isWakingInstance &&
                      instance.canWake &&
                      instance.link == LinkQuality.offline
                  ? () => controller.wakeInstance(instance.id)
                  : null,
              onCancelWake: isWakingInstance
                  ? () => controller.cancelWake(instance.id)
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
              controlsPanel,
            ],
            if (shelfGames.isNotEmpty) ...[
              SizedBox(height: palette.isCompact ? 16 : 22),
              Text(
                'Recently Played',
                style: TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  color: palette.fg,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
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
}

class _InstanceBanner extends StatelessWidget {
  const _InstanceBanner({
    required this.instance,
    required this.isDemoMode,
    required this.isWaking,
    required this.onOpenDevices,
    this.wakingElapsed,
    this.onWake,
    this.onCancelWake,
  });

  final PairedInstance instance;
  final bool isDemoMode;
  final bool isWaking;
  final Duration? wakingElapsed;
  final VoidCallback onOpenDevices;
  final VoidCallback? onWake;
  final VoidCallback? onCancelWake;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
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
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.surfaceOverlay,
                  borderRadius: BorderRadius.circular(palette.radiusInput),
                  border: Border.all(color: palette.borderStrong),
                ),
                child: Icon(
                  _iconForKind(instance.kind),
                  color: palette.accentAlt,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            instance.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.fg,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isDemoMode) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(
                                alpha: palette.isDark ? 0.2 : 0.14,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Demo',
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
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${instance.os.label} · Signed in as ${instance.activeAccount}',
                      style: TextStyle(color: palette.fgMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isWaking)
                WakingStatusBadge(elapsed: wakingElapsed ?? Duration.zero)
              else
                InkWell(
                  onTap: onOpenDevices,
                  borderRadius: BorderRadius.circular(palette.radiusControl),
                  child: LinkStatusBadge(link: instance.link),
                ),
            ],
          ),
          if (isWaking) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.accentAlt,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Waiting for ${instance.name} to respond on LAN…',
                    style: TextStyle(color: palette.fgMuted, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: onCancelWake,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ] else if (onWake != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${instance.name} is offline. Send a Wake-on-LAN packet over your local network.',
                    style: TextStyle(color: palette.fgMuted, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: onWake,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.power_settings_new_rounded, size: 16),
                  label: const Text('Wake'),
                ),
              ],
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
    final eyebrow = isStarting
        ? 'STARTING'
        : isStopping
        ? 'STOPPING'
        : isRunning
        ? 'NOW PLAYING'
        : 'CONTINUE PLAYING';
    final eyebrowColor = isStarting
        ? (awaitingHostConfirmation ? palette.warning : palette.accentAlt)
        : isStopping
        ? palette.danger
        : isRunning
        ? palette.accentAlt
        : palette.fgMuted;

    return HudPanel(
      highlighted: isRunning || isStarting,
      showCorners: true,
      padding: EdgeInsets.all(palette.isCompact ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GameHeroBanner(game: game, cache: thumbnailCache),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                eyebrow,
                style: CaskadeTheme.hudLabelStyle.copyWith(color: eyebrowColor),
              ),
              const Spacer(),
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
          const SizedBox(height: 10),
          Text(
            game.title,
            style: TextStyle(
              fontFamily: CaskadeTokens.fontDisplay,
              color: palette.fg,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${game.platform} · ${game.source} · ${game.formattedPlaytime}',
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
          Row(
            children: [
              if (isStarting)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: null,
                    icon: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: awaitingHostConfirmation
                            ? palette.warning
                            : palette.accentAlt,
                      ),
                    ),
                    label: const Text('Starting…'),
                  ),
                )
              else if (isRunning) ...[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isStopping ? null : onOpenRemote,
                    icon: const Icon(Icons.gamepad_outlined, size: 18),
                    label: const Text('Control on TV'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: isStopping ? null : onStop,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.danger,
                    side: BorderSide(
                      color: palette.danger.withValues(alpha: 0.55),
                    ),
                  ),
                  icon: isStopping
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.danger,
                          ),
                        )
                      : const Icon(Icons.stop_rounded, size: 18),
                  label: Text(isStopping ? 'Stopping…' : 'Stop…'),
                ),
              ] else
                Expanded(
                  child: FilledButton.icon(
                    onPressed: canLaunch ? onPlay : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                    label: Text('Play on ${instance.name}'),
                  ),
                ),
            ],
          ),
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
              '${game.platform} · ${game.formattedPlaytime}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.fgMuted, fontSize: 12),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: canLaunch ? onPlay : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: const Text('Play'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyNoDevices extends StatelessWidget {
  const _EmptyNoDevices({required this.onOpenDevices});

  final VoidCallback onOpenDevices;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: HudPanel(
            showCorners: true,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.devices_other_rounded,
                  size: 40,
                  color: palette.accentAlt,
                ),
                const SizedBox(height: 12),
                Text(
                  'Pair with your Caskade PC',
                  style: TextStyle(
                    fontFamily: CaskadeTokens.fontDisplay,
                    color: palette.fg,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Connect directly over your home network to browse your library, launch games, and drive console mode from your phone.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.fgMuted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onOpenDevices,
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Pair a device'),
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
