import AVFoundation
import Flutter
import Foundation
import UIKit

/// Platform channel bridge for iOS camera permissions and on-device QR code
/// pairing scans (`dev.caskade.app/qr_scanner`).
///
/// Camera frames are processed ephemerally on-device via `AVCaptureSession`
/// and decoded QR payloads are never logged or stored. The live preview is
/// shown through the `dev.caskade.app/qr_scanner_preview` platform view.
public final class QrScannerChannel: NSObject, FlutterPlugin, AVCaptureMetadataOutputObjectsDelegate {
  private static let channelName = "dev.caskade.app/qr_scanner"
  static let previewViewType = "dev.caskade.app/qr_scanner_preview"

  private let channel: FlutterMethodChannel
  private let sessionQueue = DispatchQueue(label: "dev.caskade.app.qr_scanner")
  private var captureSession: AVCaptureSession?
  private var isScanning = false

  /// Main-thread copy of the running session for the preview layers.
  private var previewSession: AVCaptureSession?
  private let previewViews = NSHashTable<QrScannerPreviewView>.weakObjects()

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
    registrar.register(
      QrScannerPreviewFactory(scanner: instance),
      withId: previewViewType
    )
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
      DispatchQueue.main.async { [weak self] in
        self?.setPreviewSession(session)
      }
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
      DispatchQueue.main.async { [weak self] in
        self?.setPreviewSession(nil)
      }
    }
  }

  // MARK: - Live preview (main thread)

  private func setPreviewSession(_ session: AVCaptureSession?) {
    previewSession = session
    for view in previewViews.allObjects {
      view.previewLayer.session = session
    }
  }

  fileprivate func attachPreview(_ view: QrScannerPreviewView) {
    previewViews.add(view)
    view.previewLayer.session = previewSession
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

/// Creates the live camera preview views Flutter embeds in the scanner sheet.
final class QrScannerPreviewFactory: NSObject, FlutterPlatformViewFactory {
  private let scanner: QrScannerChannel

  init(scanner: QrScannerChannel) {
    self.scanner = scanner
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let view = QrScannerPreviewView(frame: frame)
    scanner.attachPreview(view)
    return QrScannerPlatformView(previewView: view)
  }
}

/// Platform view wrapper around a `QrScannerPreviewView`.
final class QrScannerPlatformView: NSObject, FlutterPlatformView {
  private let previewView: QrScannerPreviewView

  init(previewView: QrScannerPreviewView) {
    self.previewView = previewView
    super.init()
  }

  func view() -> UIView {
    return previewView
  }
}

/// View backed by an `AVCaptureVideoPreviewLayer` showing the scanner session.
/// Frames are only displayed, never copied or stored.
final class QrScannerPreviewView: UIView {
  override class var layerClass: AnyClass {
    return AVCaptureVideoPreviewLayer.self
  }

  var previewLayer: AVCaptureVideoPreviewLayer {
    // layerClass guarantees the backing layer type.
    return layer as! AVCaptureVideoPreviewLayer
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .black
    previewLayer.videoGravity = .resizeAspectFill
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    previewLayer.videoGravity = .resizeAspectFill
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    // Keep the preview upright when a tablet rotates.
    guard let connection = previewLayer.connection,
          connection.isVideoOrientationSupported,
          let interfaceOrientation = window?.windowScene?.interfaceOrientation,
          let videoOrientation = AVCaptureVideoOrientation(
            rawValue: interfaceOrientation.rawValue
          ) else {
      return
    }
    connection.videoOrientation = videoOrientation
  }
}
