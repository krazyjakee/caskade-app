import AVFoundation
import Flutter
import Foundation
import UIKit

/// Platform channel bridge for iOS camera permissions and on-device QR code
/// pairing scans (`dev.caskade.app/qr_scanner`).
///
/// Camera frames are processed ephemerally on-device via `AVCaptureSession`
/// and decoded QR payloads are never logged or stored.
public final class QrScannerChannel: NSObject, FlutterPlugin, AVCaptureMetadataOutputObjectsDelegate {
  private static let channelName = "dev.caskade.app/qr_scanner"

  private let channel: FlutterMethodChannel
  private let sessionQueue = DispatchQueue(label: "dev.caskade.app.qr_scanner")
  private var captureSession: AVCaptureSession?
  private var isScanning = false

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = QrScannerChannel(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "checkCameraPermission":
      result(currentPermissionState())
    case "requestCameraPermission":
      requestCameraPermission(result: result)
    case "startScan":
      startScan()
      result(nil)
    case "stopScan":
      stopScan()
      result(nil)
    case "openAppSettings":
      openAppSettings()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Permissions

  private func hasCameraDevice() -> Bool {
    return AVCaptureDevice.default(for: .video) != nil
  }

  private func currentPermissionState() -> String {
    guard hasCameraDevice() else {
      return "unavailable"
    }
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      return "granted"
    case .notDetermined:
      return "denied"
    case .denied, .restricted:
      return "permanentlyDenied"
    @unknown default:
      return "unavailable"
    }
  }

  private func requestCameraPermission(result: @escaping FlutterResult) {
    guard hasCameraDevice() else {
      result("unavailable")
      return
    }
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      result("granted")
    case .denied, .restricted:
      result("permanentlyDenied")
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async {
          result(granted ? "granted" : "permanentlyDenied")
        }
      }
    @unknown default:
      result("unavailable")
    }
  }

  private func openAppSettings() {
    DispatchQueue.main.async {
      guard let url = URL(string: UIApplication.openSettingsURLString),
            UIApplication.shared.canOpenURL(url) else {
        return
      }
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
  }

  // MARK: - Scanning

  private func startScan() {
    guard currentPermissionState() == "granted" else {
      return
    }
    sessionQueue.async { [weak self] in
      guard let self = self, !self.isScanning else {
        return
      }
      guard let device = AVCaptureDevice.default(for: .video),
            let input = try? AVCaptureDeviceInput(device: device) else {
        return
      }
      let session = AVCaptureSession()
      guard session.canAddInput(input) else {
        return
      }
      session.addInput(input)

      let metadataOutput = AVCaptureMetadataOutput()
      guard session.canAddOutput(metadataOutput) else {
        return
      }
      session.addOutput(metadataOutput)
      metadataOutput.setMetadataObjectsDelegate(self, queue: self.sessionQueue)
      if metadataOutput.availableMetadataObjectTypes.contains(.qr) {
        metadataOutput.metadataObjectTypes = [.qr]
      }

      self.captureSession = session
      self.isScanning = true
      session.startRunning()
    }
  }

  private func stopScan() {
    sessionQueue.async { [weak self] in
      guard let self = self else {
        return
      }
      self.isScanning = false
      if let session = self.captureSession {
        if session.isRunning {
          session.stopRunning()
        }
        self.captureSession = nil
      }
    }
  }

  public func metadataOutput(
    _ output: AVCaptureMetadataOutput,
    didOutput metadataObjects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    guard isScanning else {
      return
    }
    for object in metadataObjects {
      guard let readable = object as? AVMetadataMachineReadableCodeObject,
            readable.type == .qr,
            let payload = readable.stringValue,
            !payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        continue
      }
      DispatchQueue.main.async { [weak self] in
        self?.channel.invokeMethod("onQrCode", arguments: payload)
      }
      break
    }
  }
}
