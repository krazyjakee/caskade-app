import Flutter
import Foundation
import UIKit

#if canImport(ActivityKit)
import ActivityKit
#endif

/// Platform channel bridge for iOS active-session quick controls
/// (`dev.caskade.app/active_session`).
///
/// Manages optional ActivityKit Live Activities on iOS 16.2+ and routes
/// `caskade://session/remote` and `caskade://session/stop` deep links back to
/// Flutter.
public final class ActiveSessionChannel: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private static let channelName = "dev.caskade.app/active_session"

  private let channel: FlutterMethodChannel
  private var pendingAction: String?

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = ActiveSessionChannel(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
    registrar.addSceneDelegate(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "areNotificationsEnabled", "requestPermission":
      result(areLiveActivitiesEnabled())
    case "showOrUpdate":
      guard let args = call.arguments as? [String: Any],
            let gameId = args["gameId"] as? String,
            let gameTitle = args["gameTitle"] as? String,
            let instanceId = args["instanceId"] as? String,
            let instanceName = args["instanceName"] as? String else {
        result(nil)
        return
      }
      let startedAtMillis = (args["startedAtMillis"] as? NSNumber)?.doubleValue
      let startedAt = startedAtMillis.map { Date(timeIntervalSince1970: $0 / 1000.0) } ?? Date()
      showOrUpdate(
        gameId: gameId,
        gameTitle: gameTitle,
        instanceId: instanceId,
        instanceName: instanceName,
        startedAt: startedAt
      )
      result(nil)
    case "clear":
      clear()
      result(nil)
    case "takePendingAction":
      let action = pendingAction
      pendingAction = nil
      result(action)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - URL routing (UIApplicationDelegate & UISceneDelegate)

  public func application(
    _ application: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    guard let action = parseSessionAction(from: url) else {
      return false
    }
    dispatchAction(action)
    return true
  }

  public func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let contexts = connectionOptions?.urlContexts else {
      return false
    }
    for context in contexts {
      if let action = parseSessionAction(from: context.url) {
        pendingAction = action
        return true
      }
    }
    return false
  }

  public func scene(
    _ scene: UIScene,
    openURLContexts URLContexts: Set<UIOpenURLContext>
  ) -> Bool {
    var handled = false
    for context in URLContexts {
      if let action = parseSessionAction(from: context.url) {
        dispatchAction(action)
        handled = true
      }
    }
    return handled
  }

  // MARK: - Helpers

  private func parseSessionAction(from url: URL) -> String? {
    guard url.scheme?.lowercased() == "caskade",
          url.host?.lowercased() == "session" else {
      return nil
    }
    switch url.path.lowercased() {
    case "/remote", "remote":
      return "openRemote"
    case "/stop", "stop":
      return "stopGame"
    default:
      return nil
    }
  }

  private func dispatchAction(_ action: String) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onAction", arguments: action)
    }
  }

  private func areLiveActivitiesEnabled() -> Bool {
    #if canImport(ActivityKit)
    if #available(iOS 16.2, *) {
      return ActivityAuthorizationInfo().areActivitiesEnabled
    }
    #endif
    return false
  }

  private func showOrUpdate(
    gameId: String,
    gameTitle: String,
    instanceId: String,
    instanceName: String,
    startedAt: Date
  ) {
    #if canImport(ActivityKit)
    if #available(iOS 16.2, *) {
      guard ActivityAuthorizationInfo().areActivitiesEnabled else {
        return
      }
      let state = CaskadeSessionAttributes.ContentState(
        gameId: gameId,
        gameTitle: gameTitle,
        instanceName: instanceName,
        startedAt: startedAt
      )
      let content = ActivityContent(state: state, staleDate: nil)

      Task {
        let existing = Activity<CaskadeSessionAttributes>.activities
        if let matching = existing.first(where: { $0.attributes.instanceId == instanceId }) {
          await matching.update(content)
          for stale in existing where stale.id != matching.id {
            await stale.end(nil, dismissalPolicy: .immediate)
          }
          return
        }

        for stale in existing {
          await stale.end(nil, dismissalPolicy: .immediate)
        }

        let attributes = CaskadeSessionAttributes(instanceId: instanceId)
        _ = try? Activity<CaskadeSessionAttributes>.request(
          attributes: attributes,
          content: content,
          pushType: nil
        )
      }
    }
    #endif
  }

  private func clear() {
    #if canImport(ActivityKit)
    if #available(iOS 16.2, *) {
      Task {
        for activity in Activity<CaskadeSessionAttributes>.activities {
          await activity.end(nil, dismissalPolicy: .immediate)
        }
      }
    }
    #endif
  }
}
