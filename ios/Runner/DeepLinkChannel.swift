import Flutter
import Foundation
import UIKit

/// Platform channel bridge for incoming `caskade://pair` and
/// `caskade://install?url=…` OS deep links (`dev.caskade.app/deep_links`).
///
/// Cooperates cleanly with `ActiveSessionChannel` (which handles
/// `caskade://session/...` URLs) by returning `false` for other URLs.
/// Raw pairing URLs contain single-use capability grants, and install URLs
/// can carry signed download tokens: neither is ever logged. Dart validates
/// install URLs before anything is sent.
public final class DeepLinkChannel: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private static let channelName = "dev.caskade.app/deep_links"

  private let channel: FlutterMethodChannel
  private var pendingLink: String?
  private var isDartReady = false

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = DeepLinkChannel(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
    registrar.addSceneDelegate(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "takeInitialLink":
      isDartReady = true
      let initial = pendingLink
      pendingLink = nil
      result(initial)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - UIApplicationDelegate

  public func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [AnyHashable: Any] = [:]
  ) -> Bool {
    if let url = launchOptions[UIApplication.LaunchOptionsKey.url] as? URL,
       isCaskadeLinkUrl(url) {
      pendingLink = url.absoluteString
    }
    return true
  }

  public func application(
    _ application: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    guard isCaskadeLinkUrl(url) else {
      return false
    }
    dispatchOrQueue(url.absoluteString)
    return true
  }

  // MARK: - FlutterSceneLifeCycleDelegate

  public func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let contexts = connectionOptions?.urlContexts else {
      return false
    }
    for context in contexts where isCaskadeLinkUrl(context.url) {
      pendingLink = context.url.absoluteString
      return true
    }
    return false
  }

  public func scene(
    _ scene: UIScene,
    openURLContexts URLContexts: Set<UIOpenURLContext>
  ) -> Bool {
    var handled = false
    for context in URLContexts where isCaskadeLinkUrl(context.url) {
      dispatchOrQueue(context.url.absoluteString)
      handled = true
    }
    return handled
  }

  // MARK: - Helpers

  private func isCaskadeLinkUrl(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "caskade" else {
      return false
    }
    let host = url.host?.lowercased()
    return host == "pair" || host == "install"
  }

  private func dispatchOrQueue(_ rawLink: String) {
    guard isDartReady else {
      pendingLink = rawLink
      return
    }
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onLink", arguments: rawLink)
    }
  }
}
