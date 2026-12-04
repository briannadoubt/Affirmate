//
//  AffirmateCryptoTests.swift
//  AffirmateTests
//
//  Created by Bri on 10/22/22.
//

#if os(watchOS)
@testable import AffirmateWatch
#else
@testable import Affirmate
#endif
import CryptoKit
import XCTest

final class AffirmateCryptoTests: XCTestCase {
    
    var crypto: AffirmateCrypto!
    let chatId = UUID()
    let messageText = "Test message"
    var keychain: Keychain!

    override func setUpWithError() throws {
        self.keychain = Keychain()
        do { try keychain.removeAll() } catch { }
        self.crypto = AffirmateCrypto(keychain: keychain)
        try super.setUpWithError()
    }

    override func tearDownWithError() throws {
        do { try keychain.removeAll() } catch { }
        self.crypto = nil
        self.keychain = nil
        try super.tearDownWithError()
    }

    func test_generateSalt() async throws {
        let salt = try await crypto.generateSalt()
        XCTAssertEqual(salt.count, 32)
    }
    
    func test_generateSigningKeyPair() async throws {
        let (signingPublicKey, signingPrivateKey) = try await crypto.generateSigningKeyPair(for: chatId)
        XCTAssertEqual(signingPublicKey.count, 32)
        XCTAssertEqual(signingPrivateKey.count, 32)
        XCTAssertNoThrow(try Curve25519.Signing.PublicKey(rawRepresentation: signingPublicKey))
        XCTAssertNoThrow(try Curve25519.Signing.PrivateKey(rawRepresentation: signingPrivateKey))
    }
    
    func test_generateEncryptionKeyPair() async throws {
        let (encryptionPublicKey, encryptionPrivateKey) = try await crypto.generateEncryptionKeyPair(for: chatId)
        XCTAssertEqual(encryptionPublicKey.count, 32)
        XCTAssertEqual(encryptionPrivateKey.count, 32)
        XCTAssertNoThrow(try Curve25519.KeyAgreement.PublicKey(rawRepresentation: encryptionPublicKey))
        XCTAssertNoThrow(try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: encryptionPrivateKey))
    }
    
    func test_signingKey_for_chatId() async throws {
        let signingKey = await crypto.signingKey(for: chatId)
        XCTAssertEqual(signingKey, "keys.signing." + chatId.uuidString)
    }
    
    func test_encryptionKey_for_chatId() async throws {
        let privateEncryptionKey = await crypto.encryptionKey(for: chatId)
        XCTAssertEqual(privateEncryptionKey, "keys.encryption." + chatId.uuidString)
    }
    
    func test_store_signingKey() async throws {
        let (_, privateKey) = try await crypto.generateSigningKeyPair(for: chatId)
        XCTAssertNoThrow(try Curve25519.Signing.PrivateKey(rawRepresentation: privateKey))
    }
    
    func test_store_encryptionKey() async throws {
        let (_, privateEncryptionKey) = try await crypto.generateEncryptionKeyPair(for: chatId)
        XCTAssertNoThrow(try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateEncryptionKey))
    }
    
    func test_getPrivateEncryptionKey() async throws {
        let (_, privateEncryptionKeyData) = try await crypto.generateEncryptionKeyPair(for: chatId)
        let wrappedPrivateEncryptionKey = try await crypto.getPrivateEncryptionKey(for: chatId)
        let privateEncryptionKey = try XCTUnwrap(wrappedPrivateEncryptionKey)
        let expectedOutput = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateEncryptionKeyData)
        XCTAssertEqual(privateEncryptionKey.rawRepresentation.base64EncodedString(), expectedOutput.rawRepresentation.base64EncodedString())
    }
    
    func test_getPrivateSigningKey() async throws {
        let (_, privateSigningKeyData) = try await crypto.generateSigningKeyPair(for: chatId)
        let wrappedPrivateSigningKey = try await crypto.getPrivateSigningKey(for: chatId)
        let privateEncryptionKey = try XCTUnwrap(wrappedPrivateSigningKey)
        let expectedOutput = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateSigningKeyData)
        XCTAssertEqual(privateEncryptionKey.rawRepresentation.base64EncodedString(), expectedOutput.rawRepresentation.base64EncodedString())
    }
    
    func test_encrypt() async throws {
        let messageTextData = try XCTUnwrap(messageText.data(using: .utf8))
        let salt = try await crypto.generateSalt()
        let (_, privateSigningKeyData) = try await crypto.generateSigningKeyPair(for: chatId)
        let (publicEncryptionKeyData, _) = try await crypto.generateEncryptionKeyPair(for: chatId)
        let privateSigningKey = try Curve25519.Signing.PrivateKey(rawRepresentation: privateSigningKeyData)
        let publicEncryptionKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: publicEncryptionKeyData)
        let _ = try await crypto.encrypt(messageTextData, salt: salt, to: publicEncryptionKey, signedBy: privateSigningKey)
    }
    
    func test_decrypt() async throws {
        let messageTextData = try XCTUnwrap(messageText.data(using: .utf8))
        let salt = try await crypto.generateSalt()
        let (publicSigningKeyData, privateSigningKeyData) = try await crypto.generateSigningKeyPair(for: chatId)
        let (publicEncryptionKeyData, privateEncryptionKeyData) = try await crypto.generateEncryptionKeyPair(for: chatId)
        let privateSigningKey = try Curve25519.Signing.PrivateKey(rawRepresentation: privateSigningKeyData)
        let publicEncryptionKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: publicEncryptionKeyData)
        let sealedMessage = try await crypto.encrypt(messageTextData, salt: salt, to: publicEncryptionKey, signedBy: privateSigningKey)
        
        let privateEncryptionKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateEncryptionKeyData)
        let publicSigningKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicSigningKeyData)
        let decryptedData = try await crypto.decrypt(sealedMessage, salt: salt, using: privateEncryptionKey, from: publicSigningKey)
        
        let decryptedText = try XCTUnwrap(String(data: decryptedData, encoding: .utf8))
        
        XCTAssertEqual(decryptedText, messageText)
    }
    
    // MARK: - Key provisioning (issue #2)
    
    func test_publicKeys_persistsPrivateKeysMatchingReturnedPublicKeys() async throws {
        let publicKeys = try await crypto.publicKeys(for: chatId)
        let signingPrivateKey = try await XCTUnwrapAsync(await crypto.getPrivateSigningKey(for: chatId))
        let encryptionPrivateKey = try await XCTUnwrapAsync(await crypto.getPrivateEncryptionKey(for: chatId))
        XCTAssertEqual(signingPrivateKey.publicKey.rawRepresentation, publicKeys.signingKey)
        XCTAssertEqual(encryptionPrivateKey.publicKey.rawRepresentation, publicKeys.encryptionKey)
    }
    
    func test_publicKeys_whenRetried_returnsSameKeys() async throws {
        let first = try await crypto.publicKeys(for: chatId)
        let second = try await crypto.publicKeys(for: chatId)
        XCTAssertEqual(first.signingKey, second.signingKey)
        XCTAssertEqual(first.encryptionKey, second.encryptionKey)
    }
    
    func test_publicKeys_whenCalledConcurrently_allMatchKeychain() async throws {
        // Simulates a double-tapped "Join": whichever upload the server accepts must match the Keychain.
        let crypto = try XCTUnwrap(self.crypto)
        let chatId = self.chatId
        let results = try await withThrowingTaskGroup(of: Data.self) { group in
            for _ in 0..<8 {
                group.addTask { try await crypto.publicKeys(for: chatId).encryptionKey }
            }
            return try await group.reduce(into: [Data]()) { $0.append($1) }
        }
        let stored = try await XCTUnwrapAsync(await crypto.getPrivateEncryptionKey(for: chatId))
        XCTAssertEqual(Set(results), [stored.publicKey.rawRepresentation])
    }
    
    func test_publicKeys_whenOnlyOneHalfStored_regeneratesBoth() async throws {
        let orphanedSigningKey = Curve25519.Signing.PrivateKey()
        try await crypto.store(privateKey: orphanedSigningKey, for: chatId)
        let publicKeys = try await crypto.publicKeys(for: chatId)
        XCTAssertNotEqual(publicKeys.signingKey, orphanedSigningKey.publicKey.rawRepresentation)
        let signingPrivateKey = try await XCTUnwrapAsync(await crypto.getPrivateSigningKey(for: chatId))
        let encryptionPrivateKey = try await XCTUnwrapAsync(await crypto.getPrivateEncryptionKey(for: chatId))
        XCTAssertEqual(signingPrivateKey.publicKey.rawRepresentation, publicKeys.signingKey)
        XCTAssertEqual(encryptionPrivateKey.publicKey.rawRepresentation, publicKeys.encryptionKey)
    }
    
    func test_publicKeys_keysAreScopedPerChat() async throws {
        let first = try await crypto.publicKeys(for: chatId)
        let second = try await crypto.publicKeys(for: UUID())
        XCTAssertNotEqual(first.signingKey, second.signingKey)
        XCTAssertNotEqual(first.encryptionKey, second.encryptionKey)
    }
    
    func test_publicKeys_whenKeychainWriteFails_throwsInsteadOfReturningKeys() async throws {
        // An access group this process isn't entitled to makes every Keychain write fail.
        let unwritableKeychain = Keychain(accessGroup: "invalid.affirmate.tests.\(UUID().uuidString)")
        if (try? unwritableKeychain.set(Data([1]), key: "probe")) != nil {
            try? unwritableKeychain.remove("probe")
            throw XCTSkip("This environment does not enforce keychain access groups.")
        }
        let crypto = AffirmateCrypto(keychain: unwritableKeychain)
        let chatId = self.chatId
        // Public keys must never be handed out for upload when the private halves can't be stored.
        await XCTAssertThrowsErrorAsync(try await crypto.publicKeys(for: chatId))
    }
    
    func test_generateEncryptionKeyPair_whenKeychainWriteFails_throws() async throws {
        let unwritableKeychain = Keychain(accessGroup: "invalid.affirmate.tests.\(UUID().uuidString)")
        if (try? unwritableKeychain.set(Data([1]), key: "probe")) != nil {
            try? unwritableKeychain.remove("probe")
            throw XCTSkip("This environment does not enforce keychain access groups.")
        }
        let crypto = AffirmateCrypto(keychain: unwritableKeychain)
        let chatId = self.chatId
        await XCTAssertThrowsErrorAsync(try await crypto.generateEncryptionKeyPair(for: chatId))
        await XCTAssertThrowsErrorAsync(try await crypto.generateSigningKeyPair(for: chatId))
    }
}

private func XCTUnwrapAsync<T>(_ expression: @autoclosure () async throws -> T?, file: StaticString = #filePath, line: UInt = #line) async throws -> T {
    let value = try await expression()
    return try XCTUnwrap(value, file: file, line: line)
}

private func XCTAssertThrowsErrorAsync<T>(_ expression: @autoclosure () async throws -> T, file: StaticString = #filePath, line: UInt = #line) async {
    do {
        _ = try await expression()
        XCTFail("Expected an error to be thrown", file: file, line: line)
    } catch { }
}
