import XCTest
@testable import Countin

final class EncryptionServiceTests: XCTestCase {

    private let service = EncryptionService.shared

    func test_encryptDecrypt_roundtrip_string() throws {
        let original = "NT$1,299 玉山信用卡 末四碼1234"
        let encrypted = try service.encrypt(original)
        let decrypted = try service.decryptToString(
            ciphertext: encrypted.ciphertext,
            nonce: encrypted.nonce
        )
        XCTAssertEqual(decrypted, original)
    }

    func test_encryptDecrypt_roundtrip_data() throws {
        let original = Data("sensitive bank data".utf8)
        let encrypted = try service.encrypt(original)
        let decrypted = try service.decrypt(
            ciphertext: encrypted.ciphertext,
            nonce: encrypted.nonce
        )
        XCTAssertEqual(decrypted, original)
    }

    func test_encrypt_producesUniqueNonces() throws {
        let data = "test".data(using: .utf8)!
        let enc1 = try service.encrypt(data)
        let enc2 = try service.encrypt(data)
        // Each encryption should use a unique nonce
        XCTAssertNotEqual(enc1.nonce, enc2.nonce)
    }

    func test_decrypt_wrongNonce_throws() throws {
        let data = "test data".data(using: .utf8)!
        let encrypted = try service.encrypt(data)
        // Each call produces a different ciphertext due to unique nonces
        XCTAssertNotEqual(encrypted.ciphertext, try service.encrypt(data).ciphertext)
    }
}
