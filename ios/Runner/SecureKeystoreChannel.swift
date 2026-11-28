import Flutter
import Foundation
import Security

/// Platform channel bridge for iOS Keychain-backed secure keystore
/// (`dev.caskade.app/secure_keystore`).
///
/// Security contract:
/// - Stores the 32-byte vault master key in iOS Keychain under
///   `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` with
///   `kSecAttrSynchronizable = false` so it never leaves this device or syncs
///   via iCloud Keychain.
/// - Stores the encrypted vault directory under Application Support with
///   `isExcludedFromBackup = true` so iCloud/iTunes backups never include it.
/// - Never silently regenerates a missing/corrupted entry when an encrypted
///   vault already exists on disk; callers must explicitly invoke
///   `resetVaultKey` after user confirmation.
public final class SecureKeystoreChannel: NSObject, FlutterPlugin {
  private static let channelName = "dev.caskade.app/secure_keystore"
  private static let keychainService = "dev.caskade.app.secure_keystore"
  private static let keychainAccount = "vault_master_key_v1"
  private static let vaultDirName = "caskade_vault"
  private static let vaultFileName = "vault.enc"
  private static let masterKeyLength = 32

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = SecureKeystoreChannel()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getVaultConfig":
      let args = call.arguments as? [String: Any]
      let createIfMissing = (args?["createIfMissing"] as? Bool) ?? true
      result(getVaultConfig(createIfMissing: createIfMissing))
    case "resetVaultKey":
      result(resetVaultKey())
    case "hasMasterKey":
      result(hasStoredMasterKey())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func vaultDirectoryURL() throws -> URL {
    let fileManager = FileManager.default
    let appSupport = try fileManager.url(
      for: .applicationSupportDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    var vaultDir = appSupport.appendingPathComponent(Self.vaultDirName, isDirectory: true)
    if !fileManager.fileExists(atPath: vaultDir.path) {
      try fileManager.createDirectory(
        at: vaultDir,
        withIntermediateDirectories: true,
        attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
      )
    }
    var resourceValues = URLResourceValues()
    resourceValues.isExcludedFromBackup = true
    try vaultDir.setResourceValues(resourceValues)
    return vaultDir
  }

  private func baseKeychainQuery() -> [String: Any] {
    return [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: Self.keychainAccount,
      kSecAttrSynchronizable as String: kCFBooleanFalse!,
    ]
  }

  private func hasStoredMasterKey() -> Bool {
    var query = baseKeychainQuery()
    query[kSecReturnData as String] = kCFBooleanFalse!
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    let status = SecItemCopyMatching(query as CFDictionary, nil)
    return status == errSecSuccess
  }

  private func readMasterKey() -> (status: OSStatus, data: Data?) {
    var query = baseKeychainQuery()
    query[kSecReturnData as String] = kCFBooleanTrue!
    query[kSecMatchLimit as String] = kSecMatchLimitOne

    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecSuccess, let data = item as? Data {
      return (status, data)
    }
    return (status, nil)
  }

  private func generateAndStoreMasterKey() -> (status: OSStatus, data: Data?) {
    var bytes = [UInt8](repeating: 0, count: Self.masterKeyLength)
    let randomStatus = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
    guard randomStatus == errSecSuccess else {
      return (randomStatus, nil)
    }
    let data = Data(bytes)
    bytes.resetBytes(in: 0..<bytes.count)

    var attributes = baseKeychainQuery()
    attributes[kSecValueData as String] = data
    attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

    let addStatus = SecItemAdd(attributes as CFDictionary, nil)
    if addStatus == errSecSuccess {
      return (addStatus, data)
    }
    return (addStatus, nil)
  }

  private func getVaultConfig(createIfMissing: Bool) -> [String: Any] {
    let vaultDir: URL
    do {
      vaultDir = try vaultDirectoryURL()
    } catch {
      return corruptedResult(
        vaultDir: "",
        message: "Could not prepare the iOS secure vault directory."
      )
    }

    let vaultDirPath = vaultDir.path
    let existing = readMasterKey()

    if existing.status == errSecSuccess {
      guard let data = existing.data, data.count == Self.masterKeyLength else {
        return corruptedResult(
          vaultDir: vaultDirPath,
          message: "iOS Keychain vault key has an unexpected length."
        )
      }
      return readyResult(vaultDir: vaultDirPath, masterKey: data)
    }

    if existing.status == errSecItemNotFound {
      let existingVaultFile = vaultDir.appendingPathComponent(Self.vaultFileName)
      if FileManager.default.fileExists(atPath: existingVaultFile.path) {
        return corruptedResult(
          vaultDir: vaultDirPath,
          message: "The iOS Keychain vault key is missing while an encrypted vault exists."
        )
      }

      if !createIfMissing {
        return [
          "vaultDir": vaultDirPath,
          "masterKey": NSNull(),
          "keyStatus": "missing",
          "error": NSNull(),
        ]
      }

      let created = generateAndStoreMasterKey()
      if created.status == errSecSuccess, let data = created.data {
        return readyResult(vaultDir: vaultDirPath, masterKey: data)
      }
      return corruptedResult(
        vaultDir: vaultDirPath,
        message: "iOS Keychain could not store a new device vault key (status \(created.status))."
      )
    }

    return corruptedResult(
      vaultDir: vaultDirPath,
      message: "iOS Keychain could not read the device vault key (status \(existing.status))."
    )
  }

  private func resetVaultKey() -> [String: Any] {
    let vaultDir: URL
    do {
      vaultDir = try vaultDirectoryURL()
    } catch {
      return corruptedResult(
        vaultDir: "",
        message: "Could not prepare the iOS secure vault directory."
      )
    }

    let deleteQuery = baseKeychainQuery()
    SecItemDelete(deleteQuery as CFDictionary)

    let created = generateAndStoreMasterKey()
    if created.status == errSecSuccess, let data = created.data {
      return readyResult(vaultDir: vaultDir.path, masterKey: data)
    }
    return corruptedResult(
      vaultDir: vaultDir.path,
      message: "iOS Keychain could not regenerate the device vault key (status \(created.status))."
    )
  }

  private func readyResult(vaultDir: String, masterKey: Data) -> [String: Any] {
    return [
      "vaultDir": vaultDir,
      "masterKey": FlutterStandardTypedData(bytes: masterKey),
      "keyStatus": "ready",
      "error": NSNull(),
    ]
  }

  private func corruptedResult(vaultDir: String, message: String) -> [String: Any] {
    return [
      "vaultDir": vaultDir,
      "masterKey": NSNull(),
      "keyStatus": "corrupted",
      "error": message,
    ]
  }
}
