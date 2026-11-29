import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Method channel to the phone's own Moonlight app, which streams games from
/// a paired Caskade instance's streaming host.
const String moonlightChannelName = 'dev.caskade.app/moonlight';

/// Hands games to this phone's Moonlight app.
///
/// On Android, Moonlight starts a game from another app through its
/// exported shortcut activity, given the host's id (its `/serverinfo`
/// `uniqueid`) and the game's app name on the host. On iOS, Moonlight
/// registers no URL scheme, so it can't be opened from here: the user opens
/// it and chooses the game themselves (moonlight-stream/moonlight-ios#742).
abstract class MoonlightBridge {
  const MoonlightBridge();

  /// Whether [startGame] and [openApp] can open Moonlight on this phone.
  bool get canOpenMoonlight;

  /// Whether Moonlight is installed, or `null` when this phone won't say.
  Future<bool?> isInstalled();

  /// Starts [appName] on the host Moonlight knows as [hostId]; `false` when
  /// Moonlight couldn't be opened.
  Future<bool> startGame({required String hostId, required String appName});

  /// Opens Moonlight on its list of computers; `false` when it couldn't.
  Future<bool> openApp();

  /// Opens Moonlight's page in this phone's app store; `false` when it
  /// couldn't.
  Future<bool> openStore();
}

/// A [MoonlightBridge] for platforms without Moonlight (desktop, tests).
class NoopMoonlightBridge extends MoonlightBridge {
  const NoopMoonlightBridge();

  @override
  bool get canOpenMoonlight => false;

  @override
  Future<bool?> isInstalled() async => null;

  @override
  Future<bool> startGame({
    required String hostId,
    required String appName,
  }) async => false;

  @override
  Future<bool> openApp() async => false;

  @override
  Future<bool> openStore() async => false;
}

/// The platform's [MoonlightBridge]: the method channel on Android and iOS,
/// and a no-op elsewhere.
MoonlightBridge createDefaultMoonlightBridge() {
  if (kIsWeb) return const NoopMoonlightBridge();
  if (Platform.isAndroid) {
    return const MethodChannelMoonlightBridge(canOpenMoonlight: true);
  }
  if (Platform.isIOS) {
    return const MethodChannelMoonlightBridge(canOpenMoonlight: false);
  }
  return const NoopMoonlightBridge();
}

/// [MoonlightBridge] over [moonlightChannelName]. Missing or failing
/// platform code reads as "couldn't", never as a crash.
class MethodChannelMoonlightBridge extends MoonlightBridge {
  const MethodChannelMoonlightBridge({
    required this.canOpenMoonlight,
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(moonlightChannelName);

  @override
  final bool canOpenMoonlight;

  final MethodChannel _channel;

  @override
  Future<bool?> isInstalled() async {
    try {
      return await _channel.invokeMethod<bool>('isInstalled');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> startGame({required String hostId, required String appName}) =>
      _invoke('startGame', <String, String>{
        'hostId': hostId,
        'appName': appName,
      });

  @override
  Future<bool> openApp() => _invoke('openApp');

  @override
  Future<bool> openStore() => _invoke('openStore');

  Future<bool> _invoke(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
