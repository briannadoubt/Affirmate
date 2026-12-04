//
//  NSManagedObject+.swift
//  Affirmate
//
//  Created by Bri on 10/24/22.
//

import AffirmateShared
import CoreData

extension NSManagedObjectContext {
    
    func entity<T: NSManagedObject>(_ type: T.Type, for id: UUID) throws -> T? {
        guard let entityName = T.entity().name else {
            throw ChatError.nonexistentEntityName
        }
        let fetchRequest = NSFetchRequest<T>(entityName: entityName)
        fetchRequest.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        fetchRequest.includesSubentities = true
        fetchRequest.fetchLimit = 1
        return try fetch(fetchRequest).first
    }
    
    func exists<T: NSManagedObject>(_ object: T.Type, id: UUID) throws -> Bool {
        guard let entityName = T.entity().name else {
            throw ChatError.nonexistentEntityName
        }
        let fetchRequest = NSFetchRequest<T>(entityName: entityName)
        fetchRequest.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        fetchRequest.includesSubentities = false
        let exists = try count(for: fetchRequest) > 0
        if !exists {
            try fetch(fetchRequest).forEach({ delete($0) })
        }
        return exists
    }
    
    func doesNotExist<T: NSManagedObject>(_ object: T.Type, id: UUID) throws -> Bool {
        return try !exists(T.self, id: id)
    }
}

extension NSManagedObjectContext {
    
    /// Insert or update a `Participant` (including its public keys) from the server's representation.
    /// - Parameters:
    ///   - participantContent: The participant content recieved from the server.
    ///   - chat: The chat stored on the device with CoreData.
    /// - Returns: The inserted or updated participant. The context is not saved.
    @discardableResult
    func upsertParticipant(from participantContent: ParticipantResponse, chat: Chat) throws -> Participant {
        let participant = try entity(Participant.self, for: participantContent.id) ?? Participant(context: self)
        participant.update(from: participantContent, chat: chat)
        return participant
    }
}

extension Participant {
    
    /// Copy the server's representation of a participant, including its current public keys, onto this object.
    func update(from participantContent: ParticipantResponse, chat: Chat) {
        id = participantContent.id
        role = participantContent.role.rawValue
        userId = participantContent.user.id
        username = participantContent.user.username
        signingKey = participantContent.signingKey
        encryptionKey = participantContent.encryptionKey
        self.chat = chat
    }
}
