import Foundation
import CryptoKit

/// AES-256-GCM encryption for sensitive data fields.
/// Encryption key is stored in the Keychain and never leaves the device.
final class EncryptionService: @unchecked Sendable {

    static let shared = EncryptionService()

    private let keychainService = KeychainService.shared
    private let keyTag = "com.ratiocinator.app.encryptionKey"

    private var symmetricKey: SymmetricKey {
        get throws { try loadOrCreateKey() }
    }

    private init() {}

    // MARK: - Encrypt

    struct EncryptedData: Sendable {
        let ciphertext: Data
        let nonce: Data
    }

    func encrypt(_ plaintext: String) throws -> EncryptedData {
        guard let data = plaintext.data(using: .utf8) else {
            throw EncryptionError.invalidInput
        }
        return try encrypt(data)
    }

    func encrypt(_ data: Data) throws -> EncryptedData {
        let key = try symmetricKey
        let nonce = AES.GCM.Nonce()
        let sealedBox = try AES.GCM.seal(data, using: key, nonce: nonce)
        guard let combined = sealedBox.combined else {
            throw EncryptionError.sealFailed
        }
        return EncryptedData(
            ciphertext: combined,
            nonce: Data(nonce)
        )
    }

    // MARK: - Decrypt

    func decryptToString(ciphertext: Data, nonce: Data) throws -> String {
        let data = try decrypt(ciphertext: ciphertext, nonce: nonce)
        guard let string = String(data: data, encoding: .utf8) else {
            throw EncryptionError.invalidOutput
        }
        return string
    }

    func decrypt(ciphertext: Data, nonce: Data) throws -> Data {
        let key = try symmetricKey
        _ = try AES.GCM.Nonce(data: nonce)
        let sealedBox = try AES.GCM.SealedBox(combined: ciphertext)
        return try AES.GCM.open(sealedBox, using: key)
    }

    // MARK: - Key Management

    private func loadOrCreateKey() throws -> SymmetricKey {
        if let existingKeyData = try? keychainService.load(tag: keyTag) {
            return SymmetricKey(data: existingKeyData)
        }
        // First launch: generate and persist key
        let newKey = SymmetricKey(size: .bits256)
        let keyData = newKey.withUnsafeBytes { Data($0) }
        try keychainService.save(tag: keyTag, data: keyData)
        AppLogger.security.info("New encryption key generated and stored in Keychain")
        return newKey
    }

    // MARK: - Errors

    enum EncryptionError: LocalizedError {
        case invalidInput
        case sealFailed
        case invalidOutput
        case keyNotFound

        var errorDescription: String? {
            switch self {
            case .invalidInput:   return "Invalid input data"
            case .sealFailed:     return "Encryption sealing failed"
            case .invalidOutput:  return "Decrypted data is not valid UTF-8"
            case .keyNotFound:    return "Encryption key not found in Keychain"
            }
        }
    }
}
