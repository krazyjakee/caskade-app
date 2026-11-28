import 'package:material_ui/material_ui.dart';

import '../models/device.dart';
import '../models/game.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';
import '../widgets/status_badge.dart';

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

    final running = controller.runningGame;
    final recent = controller.recentlyPlayed;
    final continueGame = running ?? (recent.isNotEmpty ? recent.first : null);
    final shelfGames = recent
        .where((g) => g.id != continueGame?.id)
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
        const SizedBox(height: 16),
        if (continueGame != null)
          _HeroCard(
            instance: instance,
            game: continueGame,
            isRunning: running != null && running.id == continueGame.id,
            onPlay: () => controller.launchGame(continueGame.id),
            onStop: () => _confirmStop(context, continueGame.title),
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
                  canLaunch: instance.link.isReachable && game.status.canPlay,
                  onPlay: () => controller.launchGame(game.id),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _confirmStop(BuildContext context, String gameTitle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Stop $gameTitle?'),
        content: Text(
          'This ends $gameTitle on ${controller.activeInstance?.name ?? 'your computer'}. Unsaved progress may be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CaskadeTokens.danger,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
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
    required this.onPlay,
    required this.onStop,
    required this.onOpenRemote,
  });

  final PairedInstance instance;
  final GameSummary game;
  final bool isRunning;
  final VoidCallback onPlay;
  final VoidCallback onStop;
  final VoidCallback onOpenRemote;

  @override
  Widget build(BuildContext context) {
    return HudPanel(
      highlighted: isRunning,
      showCorners: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                isRunning ? 'NOW PLAYING' : 'CONTINUE PLAYING',
                style: TextStyle(
                  color: isRunning
                      ? CaskadeTokens.accentAlt
                      : CaskadeTokens.fgMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              GameStatusBadge(status: game.status),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            game.title,
            style: const TextStyle(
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
              if (isRunning) ...[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onOpenRemote,
                    icon: const Icon(Icons.gamepad_outlined, size: 18),
                    label: const Text('Control on TV'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: onStop,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: CaskadeTokens.danger,
                    side: BorderSide(
                      color: CaskadeTokens.danger.withValues(alpha: 0.55),
                    ),
                  ),
                  icon: const Icon(Icons.stop_rounded, size: 18),
                  label: const Text('Stop…'),
                ),
              ] else
                Expanded(
                  child: FilledButton.icon(
                    onPressed: instance.link.isReachable && game.status.canPlay
                        ? onPlay
                        : null,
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
