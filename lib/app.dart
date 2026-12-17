import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'data/install_queue_store.dart';
import 'data/library_cache.dart';
import 'data/thumbnail_cache.dart';
import 'l10n/l10n.dart';
import 'models/install_request.dart';
import 'platform/active_session_controls.dart';
import 'platform/deep_link_handler.dart';
import 'platform/multicast_lock.dart';
import 'platform/network_monitor.dart';
import 'platform/qr_scanner_bridge.dart';
import 'screens/appearance_sheet.dart';
import 'screens/devices_screen.dart';
import 'screens/install_queue_screen.dart';
import 'screens/library_screen.dart';
import 'screens/now_playing_screen.dart';
import 'screens/remote_screen.dart';
import 'state/appearance_controller.dart';
import 'state/companion_controller.dart';
import 'state/install_queue_controller.dart';
import 'theme/caskade_theme.dart';
import 'theme/caskade_tokens.dart';
import 'theme/nexus_backdrop.dart';
import 'transport/companion_transport.dart';
import 'transport/demo_companion_transport.dart';
import 'transport/ffi_companion_transport.dart';
import 'widgets/install_flow.dart';
import 'widgets/pairing_sheet.dart';
import 'widgets/responsive_layout.dart';

/// Compile-time preview switch (`--dart-define=CASKADE_DEMO=true`) opting into
/// offline demo household fixtures instead of the live Rust FFI transport.
const bool kCaskadeDemoMode = bool.fromEnvironment(
  'CASKADE_DEMO',
  defaultValue: false,
);

/// Root widget for the Caskade iOS and Android companion app.
class CaskadeApp extends StatefulWidget {
  const CaskadeApp({
    this.transport,
    this.activeSessionBridge,
    this.multicastLockBridge,
    this.networkMonitorBridge,
    this.deepLinkBridge,
    this.qrScannerBridge,
    this.linkInspector,
    this.appearanceController,
    this.thumbnailCache,
    this.libraryCache,
    this.installQueueStore,
    super.key,
  });

  /// Injectable transport for tests or custom FFI wiring. Defaults to
  /// [FfiCompanionTransport] unless `--dart-define=CASKADE_DEMO=true` is set.
  final CompanionTransport? transport;

  /// Injectable platform bridge for active-session quick controls. Defaults to
  /// [MethodChannelActiveSessionBridge].
  final ActiveSessionBridge? activeSessionBridge;

  /// Injectable platform bridge for Android's Wi-Fi multicast lock while the
  /// Devices tab is open. Defaults to [createDefaultMulticastLockBridge].
  final MulticastLockBridge? multicastLockBridge;

  /// Injectable platform bridge for OS network interface transition events
  /// (Wi-Fi <-> cellular <-> offline). Defaults to
  /// [createDefaultNetworkMonitorBridge].
  final NetworkMonitorBridge? networkMonitorBridge;

  /// Injectable platform bridge for incoming `caskade://pair` OS deep links.
  final DeepLinkBridge? deepLinkBridge;

  /// Injectable platform bridge for camera QR scanning.
  final QrScannerBridge? qrScannerBridge;

  /// Optional callback inspecting raw `caskade://pair` links into a redacted
  /// [PairingLinkPreview] before prompting the user to confirm pairing.
  final PairingLinkInspectorCallback? linkInspector;

  /// Optional external [AppearanceController] for custom theme presets,
  /// accent colour, density, and reduced-effects persistence or testing.
  final AppearanceController? appearanceController;

  /// Injectable LRU thumbnail cache for disk persistence or tests.
  final ThumbnailDiskCache? thumbnailCache;

  /// Injectable SQLite FTS5 library cache for offline snapshots or tests.
  final LibraryCache? libraryCache;

  /// Injectable SQLite store for the offline install queue. Defaults to the
  /// app's persistent store ([InstallQueueStore.openDefault]), or an
  /// in-memory one in demo mode.
  final InstallQueueStore? installQueueStore;

  @override
  State<CaskadeApp> createState() => _CaskadeAppState();
}

class _CaskadeAppState extends State<CaskadeApp> {
  final ValueNotifier<bool> _demoModeNotifier = ValueNotifier<bool>(
    kCaskadeDemoMode,
  );
  late CompanionTransport _transport;
  late bool _ownsTransport;
  late CompanionController _controller;
  late InstallQueueController _installQueue;
  InstallQueueStore? _persistentQueueStore;
  InstallQueueStore? _demoQueueStore;
  late AppearanceController _appearanceController;
  late bool _ownsAppearanceController;
  late DeepLinkBridge _deepLinkBridge;
  late bool _ownsDeepLinkBridge;
  late QrScannerBridge _qrScannerBridge;
  late bool _ownsQrScannerBridge;

  bool get _canToggleDemoMode =>
      widget.transport == null && (kDebugMode || kCaskadeDemoMode);

  CompanionTransport _buildTransport() {
    final injected = widget.transport;
    if (injected != null) {
      _ownsTransport = false;
      return injected;
    }
    _ownsTransport = true;
    return _demoModeNotifier.value
        ? DemoCompanionTransport()
        : FfiCompanionTransport();
  }

  CompanionController _buildController(CompanionTransport transport) {
    return CompanionController(
      transport: transport,
      activeSessionBridge: widget.activeSessionBridge,
      multicastLockBridge: widget.multicastLockBridge,
      networkMonitorBridge: widget.networkMonitorBridge,
      thumbnailCache: widget.thumbnailCache,
      libraryCache: widget.libraryCache,
    );
  }

  InstallQueueStore _queueStoreFor(CompanionTransport transport) {
    final injected = widget.installQueueStore;
    if (injected != null) return injected;
    if (transport.isDemoMode) {
      return _demoQueueStore ??= InstallQueueStore.inMemory();
    }
    return _persistentQueueStore ??= InstallQueueStore.openDefault();
  }

  InstallQueueController _buildInstallQueue() {
    return InstallQueueController(
      companion: _controller,
      store: _queueStoreFor(_transport),
    );
  }

  void _setDemoMode(bool enabled) {
    if (!_canToggleDemoMode || _demoModeNotifier.value == enabled) return;
    _demoModeNotifier.value = enabled;
    final previousController = _controller;
    final previousQueue = _installQueue;
    final previousTransport = _transport;
    final ownedPrevious = _ownsTransport;
    _transport = _buildTransport();
    _controller = _buildController(_transport);
    _installQueue = _buildInstallQueue();
    setState(() {});
    previousQueue.dispose();
    previousController.dispose();
    if (ownedPrevious) {
      unawaited(previousTransport.dispose());
    }
    unawaited(_controller.initialize());
  }

  @override
  void initState() {
    super.initState();
    _transport = _buildTransport();
    _controller = _buildController(_transport);
    _installQueue = _buildInstallQueue();
    _ownsAppearanceController = widget.appearanceController == null;
    _appearanceController =
        widget.appearanceController ?? AppearanceController();
    _ownsDeepLinkBridge = widget.deepLinkBridge == null;
    _deepLinkBridge = widget.deepLinkBridge ?? createDefaultDeepLinkBridge();
    _ownsQrScannerBridge = widget.qrScannerBridge == null;
    _qrScannerBridge = widget.qrScannerBridge ?? createDefaultQrScannerBridge();
    unawaited(_controller.initialize());
  }

  @override
  void didUpdateWidget(covariant CaskadeApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      final previousController = _controller;
      final previousQueue = _installQueue;
      final previousTransport = _transport;
      final ownedPrevious = _ownsTransport;
      _transport = _buildTransport();
      _controller = _buildController(_transport);
      _installQueue = _buildInstallQueue();
      previousQueue.dispose();
      previousController.dispose();
      if (ownedPrevious) {
        unawaited(previousTransport.dispose());
      }
      unawaited(_controller.initialize());
    } else if (oldWidget.installQueueStore != widget.installQueueStore) {
      final previousQueue = _installQueue;
      _installQueue = _buildInstallQueue();
      previousQueue.dispose();
    }
    if (oldWidget.appearanceController != widget.appearanceController) {
      if (_ownsAppearanceController) {
        _appearanceController.dispose();
      }
      _ownsAppearanceController = widget.appearanceController == null;
      _appearanceController =
          widget.appearanceController ?? AppearanceController();
    }
    if (oldWidget.deepLinkBridge != widget.deepLinkBridge) {
      if (_ownsDeepLinkBridge) {
        _deepLinkBridge.dispose();
      }
      _ownsDeepLinkBridge = widget.deepLinkBridge == null;
      _deepLinkBridge = widget.deepLinkBridge ?? createDefaultDeepLinkBridge();
    }
    if (oldWidget.qrScannerBridge != widget.qrScannerBridge) {
      if (_ownsQrScannerBridge) {
        _qrScannerBridge.dispose();
      }
      _ownsQrScannerBridge = widget.qrScannerBridge == null;
      _qrScannerBridge =
          widget.qrScannerBridge ?? createDefaultQrScannerBridge();
    }
  }

  @override
  void dispose() {
    _installQueue.dispose();
    _controller.dispose();
    _persistentQueueStore?.close();
    _demoQueueStore?.close();
    if (_ownsTransport) {
      unawaited(_transport.dispose());
    }
    _demoModeNotifier.dispose();
    if (_ownsAppearanceController) {
      _appearanceController.dispose();
    }
    if (_ownsDeepLinkBridge) {
      _deepLinkBridge.dispose();
    }
    if (_ownsQrScannerBridge) {
      _qrScannerBridge.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final osDisableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return ListenableBuilder(
      listenable: _appearanceController,
      builder: (context, _) {
        final disableAnimations =
            osDisableAnimations || _appearanceController.reduceEffects;
        final normalTheme = CaskadeTheme.fromPalette(
          _appearanceController.palette,
        );
        final highContrastTheme = CaskadeTheme.fromPalette(
          _appearanceController.highContrastPalette,
        );
        return MaterialApp(
          title: 'Caskade',
          onGenerateTitle: (context) => l10nOf(context).appTitle,
          debugShowCheckedModeBanner: false,
          locale: _appearanceController.locale,
          localizationsDelegates: caskadeLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: normalTheme,
          highContrastTheme: highContrastTheme,
          highContrastDarkTheme: highContrastTheme,
          themeAnimationDuration: disableAnimations
              ? Duration.zero
              : CaskadeTokens.motionFast,
          home: _CompanionShell(
            controller: _controller,
            installQueue: _installQueue,
            appearanceController: _appearanceController,
            deepLinkBridge: _deepLinkBridge,
            qrScannerBridge: _qrScannerBridge,
            linkInspector: widget.linkInspector,
            demoModeListenable: _canToggleDemoMode ? _demoModeNotifier : null,
            onDemoModeChanged: _canToggleDemoMode ? _setDemoMode : null,
          ),
        );
      },
    );
  }
}

class _CompanionShell extends StatefulWidget {
  const _CompanionShell({
    required this.controller,
    required this.installQueue,
    required this.appearanceController,
    required this.deepLinkBridge,
    required this.qrScannerBridge,
    this.linkInspector,
    this.demoModeListenable,
    this.onDemoModeChanged,
  });

  final CompanionController controller;
  final InstallQueueController installQueue;
  final AppearanceController appearanceController;
  final DeepLinkBridge deepLinkBridge;
  final QrScannerBridge qrScannerBridge;
  final PairingLinkInspectorCallback? linkInspector;
  final ValueListenable<bool>? demoModeListenable;
  final ValueChanged<bool>? onDemoModeChanged;

  @override
  State<_CompanionShell> createState() => _CompanionShellState();
}

class _CompanionShellState extends State<_CompanionShell>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  StreamSubscription<void>? _openRemoteSub;
  StreamSubscription<String>? _deepLinkSub;
  final List<String> _pendingDeepLinks = <String>[];
  bool _handlingDeepLink = false;

  static const _devicesTabIndex = 3;
  static const _shellContentKey = ValueKey<String>('companion-shell-content');

  List<String> _titlesFor(AppLocalizations l10n) => <String>[
    l10n.appTitle,
    l10n.navLibrary,
    l10n.navRemote,
    l10n.navDevices,
  ];

  List<NavigationRailDestination> _railDestinationsFor(
    AppLocalizations l10n,
  ) => <NavigationRailDestination>[
    NavigationRailDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.home_outlined)),
      selectedIcon: const ExcludeSemantics(child: Icon(Icons.home_rounded)),
      label: Text(l10n.navHome, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
    NavigationRailDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.grid_view_outlined)),
      selectedIcon: const ExcludeSemantics(
        child: Icon(Icons.grid_view_rounded),
      ),
      label: Text(
        l10n.navLibrary,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    NavigationRailDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.gamepad_outlined)),
      selectedIcon: const ExcludeSemantics(child: Icon(Icons.gamepad_rounded)),
      label: Text(l10n.navRemote, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
    NavigationRailDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.devices_outlined)),
      selectedIcon: const ExcludeSemantics(child: Icon(Icons.devices_rounded)),
      label: Text(
        l10n.navDevices,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  ];

  List<NavigationDestination> _barDestinationsFor(
    AppLocalizations l10n,
  ) => <NavigationDestination>[
    NavigationDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.home_outlined)),
      selectedIcon: const ExcludeSemantics(child: Icon(Icons.home_rounded)),
      label: l10n.navHome,
    ),
    NavigationDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.grid_view_outlined)),
      selectedIcon: const ExcludeSemantics(
        child: Icon(Icons.grid_view_rounded),
      ),
      label: l10n.navLibrary,
    ),
    NavigationDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.gamepad_outlined)),
      selectedIcon: const ExcludeSemantics(child: Icon(Icons.gamepad_rounded)),
      label: l10n.navRemote,
    ),
    NavigationDestination(
      icon: const ExcludeSemantics(child: Icon(Icons.devices_outlined)),
      selectedIcon: const ExcludeSemantics(child: Icon(Icons.devices_rounded)),
      label: l10n.navDevices,
    ),
  ];

  void _setTabIndex(int index) {
    if (_tabIndex == index) return;
    setState(() => _tabIndex = index);
    unawaited(widget.controller.setDevicesTabActive(index == _devicesTabIndex));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.controller.consumePendingOpenRemote()) {
      _tabIndex = 2;
    }
    _openRemoteSub = widget.controller.openRemoteRequests.listen((_) {
      if (mounted && _tabIndex != 2) {
        _setTabIndex(2);
      }
    });
    _deepLinkSub = widget.deepLinkBridge.links.listen(_enqueueDeepLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_consumeInitialDeepLink());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(widget.controller.handleAppLifecycleState(state));
  }

  @override
  void didUpdateWidget(covariant _CompanionShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      unawaited(oldWidget.controller.setDevicesTabActive(false));
      unawaited(
        widget.controller.setDevicesTabActive(_tabIndex == _devicesTabIndex),
      );
      unawaited(_openRemoteSub?.cancel());
      _openRemoteSub = widget.controller.openRemoteRequests.listen((_) {
        if (mounted && _tabIndex != 2) {
          _setTabIndex(2);
        }
      });
    }
    if (oldWidget.deepLinkBridge != widget.deepLinkBridge) {
      unawaited(_deepLinkSub?.cancel());
      _deepLinkSub = widget.deepLinkBridge.links.listen(_enqueueDeepLink);
      unawaited(_consumeInitialDeepLink());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.controller.setDevicesTabActive(false));
    unawaited(_openRemoteSub?.cancel());
    _openRemoteSub = null;
    unawaited(_deepLinkSub?.cancel());
    _deepLinkSub = null;
    _pendingDeepLinks.clear();
    super.dispose();
  }

  Future<void> _consumeInitialDeepLink() async {
    final initial = await widget.deepLinkBridge.takeInitialLink();
    if (!mounted || initial == null) return;
    _enqueueDeepLink(initial);
  }

  void _enqueueDeepLink(String rawLink) {
    final trimmed = rawLink.trim();
    if (trimmed.isEmpty) return;
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null &&
        parsed.scheme.toLowerCase() == 'caskade' &&
        parsed.host.toLowerCase() == 'session') {
      return;
    }
    if (!_pendingDeepLinks.contains(trimmed)) {
      _pendingDeepLinks.add(trimmed);
    }
    unawaited(_drainDeepLinkQueue());
  }

  void _openInstallQueue() {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => InstallQueueScreen(
            queue: widget.installQueue,
            qrScannerBridge: widget.qrScannerBridge,
            linkInspector: widget.linkInspector,
          ),
        ),
      ),
    );
  }

  /// Confirms a `caskade://install?url=…` deep link, or explains why it
  /// can't be used.
  Future<void> _handleInstallDeepLink(String rawLink) async {
    final error = InstallLink.validate(rawLink);
    if (error != null) {
      await showInstallLinkErrorDialog(context, error);
      return;
    }
    // A cold-start link can arrive before paired devices have loaded.
    await _waitUntilLoaded();
    if (!mounted) return;
    await startInstallFlow(
      context,
      queue: widget.installQueue,
      link: InstallLink.parse(rawLink),
      onOpenQueue: _openInstallQueue,
    );
  }

  Future<void> _waitUntilLoaded() async {
    final controller = widget.controller;
    if (!controller.isLoading) return;
    final loaded = Completer<void>();
    void listener() {
      if (!controller.isLoading && !loaded.isCompleted) loaded.complete();
    }

    controller.addListener(listener);
    try {
      await loaded.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {},
      );
    } finally {
      controller.removeListener(listener);
    }
  }

  Future<void> _drainDeepLinkQueue() async {
    if (_handlingDeepLink || !mounted) return;
    _handlingDeepLink = true;
    try {
      while (_pendingDeepLinks.isNotEmpty && mounted) {
        final rawLink = _pendingDeepLinks.removeAt(0);
        if (InstallLink.isInstallDeepLink(rawLink)) {
          await _handleInstallDeepLink(rawLink);
          continue;
        }
        final inspector = widget.linkInspector ?? PairingLinkInspector.inspect;
        final preview = await inspector(rawLink);
        if (!mounted) return;
        final paired = await showPairingLinkConfirmDialog(
          context,
          preview: preview,
          source: PairingLinkSource.deepLink,
          onConfirm: () => widget.controller.acceptPairingLink(rawLink),
        );
        if (paired && mounted && _tabIndex != _devicesTabIndex) {
          _setTabIndex(_devicesTabIndex);
        }
      }
    } finally {
      _handlingDeepLink = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final palette = CaskadePalette.of(context);
        final l10n = l10nOf(context);
        final textScaler = MediaQuery.textScalerOf(context);
        final titles = _titlesFor(l10n);
        final controller = widget.controller;
        final error = controller.errorMessage;
        final notice = controller.noticeMessage;
        final activeInstance = controller.activeInstance;

        void openAppearance() {
          unawaited(
            showAppearanceSheet(
              context,
              controller: widget.appearanceController,
              demoModeListenable: widget.demoModeListenable,
              onDemoModeChanged: widget.onDemoModeChanged,
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final isTablet = CaskadeBreakpoints.isTabletViewport(
              constraints.maxWidth,
            );
            final isExtendedRail = CaskadeBreakpoints.isExpandedRailViewport(
              constraints.maxWidth,
            );
            final chipMaxLabelWidth = (constraints.maxWidth * 0.34).clamp(
              72.0,
              220.0,
            );
            final appBarHeight = math.max(
              kToolbarHeight,
              textScaler.scale(20.0) + 28.0,
            );
            final navBarHeight = math.max(
              palette.isCompact ? 68.0 : 76.0,
              48.0 + textScaler.scale(16.0),
            );

            return NexusBackdrop(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                appBar: AppBar(
                  toolbarHeight: appBarHeight,
                  title: Text(
                    titles[_tabIndex],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    ListenableBuilder(
                      listenable: widget.installQueue,
                      builder: (context, _) {
                        final pending = widget.installQueue.pendingCount;
                        return Semantics(
                          container: true,
                          button: true,
                          label: l10n.installQueueButtonSemantics(pending),
                          excludeSemantics: true,
                          onTap: _openInstallQueue,
                          child: IconButton(
                            key: const ValueKey<String>('install-queue-button'),
                            tooltip: l10n.installQueueTitle,
                            onPressed: _openInstallQueue,
                            icon: Badge.count(
                              count: pending,
                              isLabelVisible: pending > 0,
                              child: const Icon(Icons.download_rounded),
                            ),
                          ),
                        );
                      },
                    ),
                    if (activeInstance != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Semantics(
                          container: true,
                          button: true,
                          label: l10n.appBarActiveInstanceSemantics(
                            activeInstance.name,
                            activeInstance.link.localizedLabel(l10n),
                          ),
                          excludeSemantics: true,
                          onTap: () => _setTabIndex(_devicesTabIndex),
                          child: ActionChip(
                            avatar: ExcludeSemantics(
                              child: Icon(
                                activeInstance.link.isReachable
                                    ? Icons.circle
                                    : Icons.circle_outlined,
                                size: 10,
                                color: activeInstance.link.isReachable
                                    ? palette.statusInstalled
                                    : palette.statusMissing,
                              ),
                            ),
                            label: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: chipMaxLabelWidth,
                              ),
                              child: Text(
                                activeInstance.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            onPressed: () => _setTabIndex(_devicesTabIndex),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Semantics(
                        container: true,
                        label: l10n.appearanceTitle,
                        button: true,
                        excludeSemantics: true,
                        onTap: openAppearance,
                        child: IconButton(
                          tooltip: l10n.actionAppearance,
                          onPressed: openAppearance,
                          icon: const Icon(Icons.palette_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                body: Row(
                  children: [
                    if (isTablet) ...[
                      SafeArea(
                        top: false,
                        right: false,
                        child: LayoutBuilder(
                          builder: (context, railConstraints) {
                            final rail = NavigationRail(
                              selectedIndex: _tabIndex,
                              onDestinationSelected: _setTabIndex,
                              extended: isExtendedRail,
                              labelType: isExtendedRail
                                  ? NavigationRailLabelType.none
                                  : NavigationRailLabelType.all,
                              destinations: _railDestinationsFor(l10n),
                            );
                            final needsScroll =
                                railConstraints.maxHeight < 380 ||
                                textScaler.scale(14) > 16.0;
                            if (!needsScroll) return rail;
                            return SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: railConstraints.maxHeight,
                                ),
                                child: IntrinsicHeight(child: rail),
                              ),
                            );
                          },
                        ),
                      ),
                      VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: palette.isHighContrast
                            ? palette.borderStrong
                            : palette.border,
                      ),
                    ],
                    Expanded(
                      key: _shellContentKey,
                      child: Column(
                        children: [
                          InstallReconnectBanners(
                            queue: widget.installQueue,
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          ),
                          if (error != null)
                            Semantics(
                              liveRegion: true,
                              container: true,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  8,
                                ),
                                child: Material(
                                  color: palette.isHighContrast
                                      ? palette.surfaceOverlay
                                      : palette.danger.withValues(
                                          alpha: palette.isDark ? 0.16 : 0.12,
                                        ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      palette.radiusInput,
                                    ),
                                    side: BorderSide(
                                      color: palette.isHighContrast
                                          ? palette.danger
                                          : palette.danger.withValues(
                                              alpha: 0.5,
                                            ),
                                      width: palette.isHighContrast ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        ExcludeSemantics(
                                          child: Icon(
                                            Icons.error_outline_rounded,
                                            size: 18,
                                            color: palette.danger,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            error,
                                            style: TextStyle(
                                              color: palette.fg,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: l10n.tooltipDismissNotice,
                                          onPressed: controller.clearError,
                                          icon: Icon(
                                            Icons.close_rounded,
                                            size: 18,
                                            color: palette.fgMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (notice != null)
                            Semantics(
                              liveRegion: true,
                              container: true,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  8,
                                ),
                                child: Material(
                                  color: palette.isHighContrast
                                      ? palette.surfaceOverlay
                                      : palette.accent.withValues(
                                          alpha: palette.isDark ? 0.16 : 0.12,
                                        ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      palette.radiusInput,
                                    ),
                                    side: BorderSide(
                                      color: palette.isHighContrast
                                          ? palette.accent
                                          : palette.accent.withValues(
                                              alpha: 0.45,
                                            ),
                                      width: palette.isHighContrast ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        ExcludeSemantics(
                                          child: Icon(
                                            Icons.info_outline_rounded,
                                            size: 18,
                                            color: palette.accent,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            notice,
                                            style: TextStyle(
                                              color: palette.fg,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: l10n.tooltipDismissNotice,
                                          onPressed: controller.clearNotice,
                                          icon: Icon(
                                            Icons.close_rounded,
                                            size: 18,
                                            color: palette.fgMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Expanded(
                            child: controller.isLoading
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const CircularProgressIndicator(),
                                        const SizedBox(height: 12),
                                        Text(l10n.homeConnecting),
                                      ],
                                    ),
                                  )
                                : IndexedStack(
                                    index: _tabIndex,
                                    children: [
                                      NowPlayingScreen(
                                        controller: controller,
                                        onOpenRemote: () => _setTabIndex(2),
                                        onOpenDevices: () =>
                                            _setTabIndex(_devicesTabIndex),
                                      ),
                                      LibraryScreen(controller: controller),
                                      RemoteScreen(controller: controller),
                                      DevicesScreen(
                                        controller: controller,
                                        qrScannerBridge: widget.qrScannerBridge,
                                        linkInspector: widget.linkInspector,
                                        installQueue: widget.installQueue,
                                        onOpenInstallQueue: _openInstallQueue,
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                bottomNavigationBar: isTablet
                    ? null
                    : NavigationBar(
                        height: navBarHeight,
                        selectedIndex: _tabIndex,
                        onDestinationSelected: _setTabIndex,
                        destinations: _barDestinationsFor(l10n),
                      ),
              ),
            );
          },
        );
      },
    );
  }
}
