//
//  ChatsObserverParticipantTests.swift
//  AffirmateTests
//

#if os(watchOS)
@testable import AffirmateWatch
#else
@testable import Affirmate
#endif
import AffirmateShared
import CoreData
import XCTest

/// Messages must always end up linked to a sender that carries the sender's public signing key, otherwise the
/// recipient can't verify (and therefore can't decrypt) them. See issue #2.
@MainActor
final class ChatsObserverParticipantTests: XCTestCase {
    
    var container: NSPersistentContainer!
    var context: NSManagedObjectContext { container.viewContext }
    let chatId = UUID()
    
    override func setUpWithError() throws {
        try super.setUpWithError()
        let model = try XCTUnwrap(Chat.entity().managedObjectModel)
        container = NSPersistentContainer(name: "AffirmateTests", managedObjectModel: model)
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType
        container.persistentStoreDescriptions = [description]
        var loadError: Error?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
    }
    
    override func tearDownWithError() throws {
        container = nil
        try super.tearDownWithError()
    }
    
    private func makeChat() throws -> Chat {
        let chat = Chat(context: context)
        chat.id = chatId
        chat.name = "Test"
        chat.salt = Data(repeating: 1, count: 32)
        try context.save()
        return chat
    }
    
    private func participantResponse(id: UUID = UUID(), username: String, signingKey: Data, encryptionKey: Data) -> ParticipantResponse {
        ParticipantResponse(
            id: id,
            role: .participant,
            user: UserParticipantResponse(id: UUID(), username: username),
            chat: ChatParticipantResponse(id: chatId),
            signingKey: signingKey,
            encryptionKey: encryptionKey
        )
    }
    
    private func messageResponse(sender: ParticipantResponse, recipient: ParticipantResponse) -> MessageResponse {
        MessageResponse(
            id: UUID(),
            text: MessageSealed(ephemeralPublicKeyData: Data([1]), ciphertext: Data([2]), signature: Data([3])),
            chat: ChatMessageResponse(id: chatId),
            sender: sender,
            recipient: recipient
        )
    }
    
    func test_storeMessage_fromUnknownSender_storesSenderWithKeys() throws {
        let chat = try makeChat()
        let observer = ChatsObserver(currentUserId: UUID(), managedObjectContext: context)
        let sender = participantResponse(username: "new", signingKey: Data("sign".utf8), encryptionKey: Data("enc".utf8))
        let recipient = participantResponse(username: "me", signingKey: Data("my-sign".utf8), encryptionKey: Data("my-enc".utf8))
        
        try observer.store(messageContent: messageResponse(sender: sender, recipient: recipient), chat: chat)
        
        let message = try XCTUnwrap(try context.fetch(NSFetchRequest<Message>(entityName: "Message")).first)
        XCTAssertEqual(message.sender?.id, sender.id)
        XCTAssertEqual(message.sender?.signingKey, sender.signingKey)
        XCTAssertEqual(message.sender?.encryptionKey, sender.encryptionKey)
        XCTAssertEqual(message.recipient?.id, recipient.id)
        XCTAssertEqual(message.recipient?.encryptionKey, recipient.encryptionKey)
    }
    
    func test_upsertParticipant_updatesExistingParticipantKeys() throws {
        let chat = try makeChat()
        let id = UUID()
        try context.upsertParticipant(from: participantResponse(id: id, username: "a", signingKey: Data("old-sign".utf8), encryptionKey: Data("old-enc".utf8)), chat: chat)
        try context.upsertParticipant(from: participantResponse(id: id, username: "a", signingKey: Data("new-sign".utf8), encryptionKey: Data("new-enc".utf8)), chat: chat)
        try context.save()
        
        let participants = try context.fetch(NSFetchRequest<Participant>(entityName: "Participant"))
        XCTAssertEqual(participants.count, 1)
        XCTAssertEqual(participants.first?.signingKey, Data("new-sign".utf8))
        XCTAssertEqual(participants.first?.encryptionKey, Data("new-enc".utf8))
    }
}
