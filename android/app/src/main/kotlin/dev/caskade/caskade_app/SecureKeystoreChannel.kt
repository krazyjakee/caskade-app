package dev.caskade.caskade_app

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Hardware-backed Android Keystore channel (`dev.caskade.app/secure_keystore`)
 * protecting the 32-byte vault master key used by Rust's encrypted keystore.
 *
 * Security contract:
 * - An AES-256-GCM wrapping key lives exclusively inside `AndroidKeyStore`.
 * - A random 32-byte vault master key is wrapped with that key and stored in
 *   private `MODE_PRIVATE` SharedPreferences (`android:allowBackup="false"`).
 * - Encrypted vault files live under `Context.noBackupFilesDir/caskade_vault`,
 *   excluded from Android Auto Backup.
 * - Corrupted or invalidated Keystore entries are reported explicitly and never
 *   silently regenerated until [resetVaultKey] is invoked after user confirmation.
 */
class SecureKeystoreChannel(private val context: Context) {
    private val secureRandom = SecureRandom()

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getVaultConfig" -> {
                val createIfMissing = call.argument<Boolean>("createIfMissing") ?: true
                result.success(getVaultConfig(createIfMissing))
            }
            "resetVaultKey" -> {
                result.success(resetVaultKey())
            }
            "hasMasterKey" -> {
                result.success(hasStoredWrappedKey())
            }
            else -> result.notImplemented()
        }
    }

    private fun vaultDirectory(): File {
        val dir = File(context.noBackupFilesDir, VAULT_DIR_NAME)
        if (!dir.exists()) {
            dir.mkdirs()
        }
        return dir
    }

    private fun prefs() = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun hasStoredWrappedKey(): Boolean =
        !prefs().getString(KEY_WRAPPED_MASTER, null).isNullOrEmpty()

    private fun getVaultConfig(createIfMissing: Boolean): Map<String, Any?> {
        val dir = vaultDirectory()
        val vaultDirPath = dir.absolutePath
        val stored = prefs().getString(KEY_WRAPPED_MASTER, null)

        if (!stored.isNullOrEmpty()) {
            return try {
                val masterKey = unwrapMasterKey(stored)
                if (masterKey.size != MASTER_KEY_BYTES) {
                    corruptedResult(
                        vaultDirPath,
                        "Android Keystore master key has an unexpected length.",
                    )
                } else {
                    readyResult(vaultDirPath, masterKey)
                }
            } catch (_: Exception) {
                corruptedResult(
                    vaultDirPath,
                    "Android Keystore could not unwrap the device vault key.",
                )
            }
        }

        // If an encrypted vault already exists on disk while the Keystore key is
        // missing, report corruption rather than silently generating a new key.
        val existingVaultFile = File(dir, VAULT_FILE_NAME)
        if (existingVaultFile.exists()) {
            return corruptedResult(
                vaultDirPath,
                "The Android Keystore vault key is missing while an encrypted vault exists.",
            )
        }

        if (!createIfMissing) {
            return mapOf(
                "vaultDir" to vaultDirPath,
                "masterKey" to null,
                "keyStatus" to "missing",
                "error" to null,
            )
        }

        return try {
            val masterKey = generateAndStoreMasterKey()
            readyResult(vaultDirPath, masterKey)
        } catch (_: Exception) {
            corruptedResult(
                vaultDirPath,
                "Android Keystore could not create a device vault key.",
            )
        }
    }

    private fun resetVaultKey(): Map<String, Any?> {
        val dir = vaultDirectory()
        val vaultDirPath = dir.absolutePath
        return try {
            deleteWrappingKeyIfPresent()
            prefs().edit().remove(KEY_WRAPPED_MASTER).commit()
            val masterKey = generateAndStoreMasterKey()
            readyResult(vaultDirPath, masterKey)
        } catch (_: Exception) {
            corruptedResult(
                vaultDirPath,
                "Android Keystore could not regenerate the device vault key.",
            )
        }
    }

    private fun readyResult(vaultDir: String, masterKey: ByteArray): Map<String, Any?> = mapOf(
        "vaultDir" to vaultDir,
        "masterKey" to masterKey,
        "keyStatus" to "ready",
        "error" to null,
    )

    private fun corruptedResult(vaultDir: String, message: String): Map<String, Any?> = mapOf(
        "vaultDir" to vaultDir,
        "masterKey" to null,
        "keyStatus" to "corrupted",
        "error" to message,
    )

    private fun generateAndStoreMasterKey(): ByteArray {
        val wrappingKey = getOrCreateWrappingKey()
        val masterKey = ByteArray(MASTER_KEY_BYTES)
        secureRandom.nextBytes(masterKey)

        val cipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, wrappingKey)
        val iv = cipher.iv
        val ciphertext = cipher.doFinal(masterKey)

        val combined = ByteArray(1 + iv.size + ciphertext.size)
        combined[0] = iv.size.toByte()
        System.arraycopy(iv, 0, combined, 1, iv.size)
        System.arraycopy(ciphertext, 0, combined, 1 + iv.size, ciphertext.size)

        val encoded = Base64.encodeToString(combined, Base64.NO_WRAP)
        val committed = prefs().edit().putString(KEY_WRAPPED_MASTER, encoded).commit()
        if (!committed) {
            masterKey.fill(0)
            throw IllegalStateException("Failed to persist wrapped master key.")
        }
        return masterKey
    }

    private fun unwrapMasterKey(encoded: String): ByteArray {
        val combined = Base64.decode(encoded, Base64.NO_WRAP)
        if (combined.size < 1 + GCM_IV_MIN_BYTES + GCM_TAG_BYTES) {
            throw IllegalStateException("Wrapped master key payload is truncated.")
        }
        val ivLength = combined[0].toInt() and 0xFF
        if (ivLength < GCM_IV_MIN_BYTES || combined.size <= 1 + ivLength + GCM_TAG_BYTES) {
            throw IllegalStateException("Wrapped master key IV length is invalid.")
        }
        val iv = combined.copyOfRange(1, 1 + ivLength)
        val ciphertext = combined.copyOfRange(1 + ivLength, combined.size)

        val wrappingKey = loadWrappingKey()
            ?: throw IllegalStateException("Android Keystore wrapping key is missing.")
        val cipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, wrappingKey, GCMParameterSpec(GCM_TAG_BITS, iv))
        return cipher.doFinal(ciphertext)
    }

    private fun loadWrappingKey(): SecretKey? {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val entry = keyStore.getEntry(KEYSTORE_ALIAS, null) as? KeyStore.SecretKeyEntry
        return entry?.secretKey
    }

    private fun getOrCreateWrappingKey(): SecretKey {
        loadWrappingKey()?.let { return it }
        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            ANDROID_KEYSTORE,
        )
        val spec = KeyGenParameterSpec.Builder(
            KEYSTORE_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()
        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }

    private fun deleteWrappingKeyIfPresent() {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        if (keyStore.containsAlias(KEYSTORE_ALIAS)) {
            keyStore.deleteEntry(KEYSTORE_ALIAS)
        }
    }

    companion object {
        const val CHANNEL_NAME = "dev.caskade.app/secure_keystore"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEYSTORE_ALIAS = "dev.caskade.app.vault_master_wrapping_key.v1"
        private const val PREFS_NAME = "dev.caskade.app.secure_keystore"
        private const val KEY_WRAPPED_MASTER = "wrapped_master_key_v1"
        private const val VAULT_DIR_NAME = "caskade_vault"
        private const val VAULT_FILE_NAME = "vault.enc"
        private const val CIPHER_TRANSFORMATION = "AES/GCM/NoPadding"
        private const val MASTER_KEY_BYTES = 32
        private const val GCM_IV_MIN_BYTES = 12
        private const val GCM_TAG_BYTES = 16
        private const val GCM_TAG_BITS = 128
    }
}
