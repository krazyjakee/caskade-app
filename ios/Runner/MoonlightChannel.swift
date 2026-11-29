import Flutter
import UIKit

/// Platform channel to the phone's Moonlight app (`dev.caskade.app/moonlight`).
///
/// Moonlight for iOS registers no URL scheme, so another app can neither
/// check that it's installed nor open it on a game
/// (moonlight-stream/moonlight-ios#742). This channel only opens its App
/// Store page; the user opens Moonlight and chooses the game there.
public final class MoonlightChannel: NSObject, FlutterPlugin {
  private static let channelName = "dev.caskade.app/moonlight"
  private static let appStoreURL = URL(string: "https://apps.apple.com/app/id1000551566")

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(MoonlightChannel(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isInstalled":
      result(nil)
    case "startGame", "openApp":
      result(false)
    case "openStore":
      guard let url = Self.appStoreURL else {
        result(false)
        return
      }
      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:]) { opened in
          result(opened)
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
