import 'package:material_ui/material_ui.dart';

import '../models/device.dart';
import '../models/game.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';
import '../widgets/launch_wait_banner.dart';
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _InstanceBanner(
          instance: instance,
          isDemoMode: controller.isDemoMode,
          onOpenDevices: onOpenDevices,
          onWake: instance.canWake && !instance.link.isReachable
              ? () => controller.wakeInstance(instance.id)
              : null,
        ),
        if (pendingLaunch != null) ...[
          const SizedBox(height: 12),
          LaunchWaitBanner(pendingLaunch: pendingLaunch),
        ],
        const SizedBox(height: 16),
        if (heroGame != null)
          _HeroCard(
            instance: instance,
            game: heroGame,
            isRunning: isHeroRunning,
            isStarting: isHeroStarting,
            awaitingHostConfirmation:
                pendingLaunch?.awaitingHostConfirmation ?? false,
            isStopping: isHeroStopping,
            canLaunch: canStartNew && heroGame.status.canPlay,
            onPlay: () => controller.launchGame(heroGame.id),
            onStop: () => _confirmStop(context, heroGame.title, instance.name),
            onOpenRemote: onOpenRemote,
          ),
        const SizedBox(height: 16),
        HudPanel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Instance controls',
                style: TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  color: CaskadeTokens.fgMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Console mode',
                  style: TextStyle(
                    color: CaskadeTokens.fg,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  instance.consoleMode
                      ? 'Fullscreen pad layout active on ${instance.name}'
                      : 'Desktop window layout active on ${instance.name}',
                  style: const TextStyle(
                    color: CaskadeTokens.fgMuted,
                    fontSize: 12,
                  ),
                ),
                value: instance.consoleMode,
                onChanged: instance.link.isReachable
                    ? (enabled) => controller.setConsoleMode(enabled)
                    : null,
              ),
              const Divider(height: 16),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Active session controls',
                  style: TextStyle(
                    color: CaskadeTokens.fg,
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
                        ? CaskadeTokens.warning
                        : CaskadeTokens.fgMuted,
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
                      onPressed: instance.link.isReachable
                          ? onOpenRemote
                          : null,
                      icon: const Icon(Icons.gamepad_outlined, size: 18),
                      label: const Text('Open remote'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (shelfGames.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text(
            'Recently Played',
            style: TextStyle(
              fontFamily: CaskadeTokens.fontDisplay,
              color: CaskadeTokens.fg,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 138,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: shelfGames.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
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
    required this.onOpenDevices,
    this.onWake,
  });

  final PairedInstance instance;
  final bool isDemoMode;
  final VoidCallback onOpenDevices;
  final VoidCallback? onWake;

  @override
  Widget build(BuildContext context) {
    return HudPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: CaskadeTokens.surfaceOverlay,
              borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
              border: Border.all(color: CaskadeTokens.borderStrong),
            ),
            child: Icon(
              _iconForKind(instance.kind),
              color: CaskadeTokens.accentAlt,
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
                        style: const TextStyle(
                          color: CaskadeTokens.fg,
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
                          color: CaskadeTokens.accent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Demo',
                          style: TextStyle(
                            fontFamily: CaskadeTokens.fontMono,
                            color: CaskadeTokens.accentAlt,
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
                  style: const TextStyle(
                    color: CaskadeTokens.fgMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (onWake != null)
            OutlinedButton(
              onPressed: onWake,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: const Text('Wake'),
            )
          else
            InkWell(
              onTap: onOpenDevices,
              borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
              child: LinkStatusBadge(link: instance.link),
            ),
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
  });

  final PairedInstance instance;
  final GameSummary game;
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
    final eyebrow = isStarting
        ? 'STARTING'
        : isStopping
        ? 'STOPPING'
        : isRunning
        ? 'NOW PLAYING'
        : 'CONTINUE PLAYING';
    final eyebrowColor = isStarting
        ? (awaitingHostConfirmation
              ? CaskadeTokens.warning
              : CaskadeTokens.accentAlt)
        : isStopping
        ? CaskadeTokens.danger
        : isRunning
        ? CaskadeTokens.accentAlt
        : CaskadeTokens.fgMuted;

    return HudPanel(
      highlighted: isRunning || isStarting,
      showCorners: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
            style: const TextStyle(
              fontFamily: CaskadeTokens.fontDisplay,
              color: CaskadeTokens.fg,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${game.platform} · ${game.source} · ${game.formattedPlaytime}',
            style: const TextStyle(color: CaskadeTokens.fgMuted, fontSize: 13),
          ),
          if (game.summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              game.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CaskadeTokens.fgMuted,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 16),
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
                            ? CaskadeTokens.warning
                            : CaskadeTokens.accentAlt,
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
                    foregroundColor: CaskadeTokens.danger,
                    side: BorderSide(
                      color: CaskadeTokens.danger.withValues(alpha: 0.55),
                    ),
                  ),
                  icon: isStopping
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CaskadeTokens.danger,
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

class _ShelfCard extends StatelessWidget {
  const _ShelfCard({
    required this.game,
    required this.canLaunch,
    required this.onPlay,
  });

  final GameSummary game;
  final bool canLaunch;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 186,
      child: HudPanel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              game.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CaskadeTokens.fg,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${game.platform} · ${game.formattedPlaytime}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: CaskadeTokens.fgMuted,
                fontSize: 12,
              ),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: HudPanel(
          showCorners: true,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.devices_other_rounded,
                size: 40,
                color: CaskadeTokens.accentAlt,
              ),
              const SizedBox(height: 12),
              const Text(
                'Pair with your Caskade PC',
                style: TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  color: CaskadeTokens.fg,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Connect directly over your home network to browse your library, launch games, and drive console mode from your phone.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: CaskadeTokens.fgMuted,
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
