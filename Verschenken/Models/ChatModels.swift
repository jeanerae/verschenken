import Foundation

struct ChatMessage: Identifiable, Equatable, Hashable {
    let id: UUID
    let senderAnonymousID: String
    let text: String
    let sentAt: Date
    let isAddressShare: Bool

    init(
        id: UUID = UUID(),
        senderAnonymousID: String,
        text: String,
        sentAt: Date = Date(),
        isAddressShare: Bool = false
    ) {
        self.id = id
        self.senderAnonymousID = senderAnonymousID
        self.text = text
        self.sentAt = sentAt
        self.isAddressShare = isAddressShare
    }
}

struct ChatThread: Identifiable, Equatable, Hashable {
    let id: UUID
    let listingID: UUID
    let ownerAnonymousID: String
    let seekerAnonymousID: String
    /// Anonymous sequential display tag for the seeker (e.g. Seeker #1)
    let seekerBadgeNumber: Int
    var messages: [ChatMessage]
    var updatedAt: Date

    var lastMessageText: String {
        messages.last?.text ?? ""
    }

    func otherParticipantID(for currentUserID: String) -> String {
        currentUserID == ownerAnonymousID ? seekerAnonymousID : ownerAnonymousID
    }
}
