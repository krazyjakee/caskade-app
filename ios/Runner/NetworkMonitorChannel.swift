import Flutter
import Foundation
import Network

/// Platform channel bridge observing iOS network path transitions
/// (`dev.caskade.app/network_monitor`) via `Network.NWPathMonitor`.
///
/// Emits `wifi`, `cellular`, `wiredEthernet`, `none`, and `other` transitions
/// on the main queue so Dart can notify `iroh` (`Endpoint::network_change`) and
/// restore `Purpose::Control` sessions cleanly after Wi-Fi/cellular handoffs.
public final class NetworkMonitorChannel: NSObject, FlutterPlugin {
  private static let channelName = "dev.caskade.app/network_monitor"

  private let channel: FlutterMethodChannel
  private let queue = DispatchQueue(label: "dev.caskade.app.network_monitor")
  private var monitor: NWPathMonitor?
  private var lastKind: String?
  private var lastInterfaceNames: [String] = []
  private var isDetached = false

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  deinit {
    stopMonitoring()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = NetworkMonitorChannel(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    instance.startMonitoring()
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    queue.async { [weak self] in
      self?.isDetached = true
      self?.cancelMonitorLocked()
    }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      startMonitoring()
      queue.async { [weak self] in
        let kind = self?.lastKind ?? "other"
        DispatchQueue.main.async {
          result(kind)
        }
      }
    case "stop":
      stopMonitoring()
      result(nil)
    case "currentInterface":
      queue.async { [weak self] in
        let kind = self?.lastKind
        DispatchQueue.main.async {
          result(kind)
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startMonitoring() {
    queue.async { [weak self] in
      guard let self = self, !self.isDetached, self.monitor == nil else {
        return
      }
      let pathMonitor = NWPathMonitor()
      pathMonitor.pathUpdateHandler = { [weak self] path in
        self?.handlePathUpdate(path)
      }
      self.monitor = pathMonitor
      pathMonitor.start(queue: self.queue)
    }
  }

  private func stopMonitoring() {
    queue.async { [weak self] in
      self?.cancelMonitorLocked()
    }
  }

  private func cancelMonitorLocked() {
    monitor?.pathUpdateHandler = nil
    monitor?.cancel()
    monitor = nil
  }

  private func handlePathUpdate(_ path: NWPath) {
    guard !isDetached else {
      return
    }
    let nextKind = classify(path)
    let nextInterfaces = path.availableInterfaces.map { $0.name }.sorted()
    let previousKind = lastKind
    let previousInterfaces = lastInterfaceNames
    lastKind = nextKind
    lastInterfaceNames = nextInterfaces

    // Suppress the initial baseline snapshot; emit every real transition or
    // underlying interface change (e.g. Wi-Fi <-> cellular or Wi-Fi subnet change).
    guard let prev = previousKind else {
      return
    }
    let kindChanged = prev != nextKind
    let interfacesChanged = previousInterfaces != nextInterfaces
    guard kindChanged || interfacesChanged else {
      return
    }

    let payload: [String: String] = [
      "kind": nextKind,
      "previousKind": prev,
    ]
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onNetworkChanged", arguments: payload)
    }
  }

  private func classify(_ path: NWPath) -> String {
    guard path.status == .satisfied else {
      return "none"
    }
    if path.usesInterfaceType(.wifi) {
      return "wifi"
    }
    if path.usesInterfaceType(.cellular) {
      return "cellular"
    }
    if path.usesInterfaceType(.wiredEthernet) {
      return "wiredEthernet"
    }
    return "other"
  }
}
