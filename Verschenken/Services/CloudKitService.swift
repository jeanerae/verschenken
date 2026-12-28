import CloudKit
import CoreLocation
import Foundation

enum CloudKitError: LocalizedError {
    case iCloudAccountUnavailable
    case missingPhotoFile
    case recordNotFound

    var errorDescription: String? {
        let lang = AppLanguage.systemDefault
        switch self {
        case .iCloudAccountUnavailable:
            switch lang {
            case .de: return "Bitte melde dich in den iPhone-Einstellungen bei iCloud an, um Fundstücke zu teilen oder Nachrichten zu senden."
            case .tr: return "Eşya paylaşmak veya mesaj göndermek için lütfen iPhone Ayarları'ndan iCloud hesabına giriş yap."
            case .en: return "Please sign in to iCloud in iPhone Settings to share items or send messages."
            }
        case .missingPhotoFile:
            switch lang {
            case .de: return "Foto konnte nicht vorbereitet werden. Bitte versuche es erneut."
            case .tr: return "Fotoğraf hazırlanamadı. Lütfen tekrar dene."
            case .en: return "Could not prepare the photo. Please try again."
            }
        case .recordNotFound:
            switch lang {
            case .de: return "Dieser Gegenstand wurde bereits abgeholt."
            case .tr: return "Bu eşya zaten alınmış."
            case .en: return "This item has already been picked up."
            }
        }
    }
}

/// Zero-cost, Apple-native Public CloudKit backend for Verschenken.
/// - Reads work for ALL users (even without an iCloud account).
/// - Writes (posting, updating, picking up, chatting) use the user's iCloud session silently
///   with zero login screen and zero personal info (only anonymous Keychain UUID is stored).
/// - Uses native CloudKit geo-queries (`CLLocation` distance predicate) & compressed CKAsset JPEGs.
actor CloudKitService {
    static let shared = CloudKitService()

    private enum RecordType {
        static let listing = "Listing"
        static let chatThread = "ChatThread"
        static let chatMessage = "ChatMessage"
        static let contentReport = "ContentReport"
    }

    private let container: CKContainer
    private let publicDB: CKDatabase
    private let photoCacheDir: URL

    private init() {
        self.container = CKContainer.default()
        self.publicDB = container.publicCloudDatabase

        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = caches.appendingPathComponent("verschenken_photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.photoCacheDir = dir
    }

    // MARK: - Account Status

    func checkAccountAvailable() async -> Bool {
        do {
            let status = try await container.accountStatus()
            return status == .available
        } catch {
            return false
        }
    }

    private func requireWriteAccess() async throws {
        let available = await checkAccountAvailable()
        if !available {
            throw CloudKitError.iCloudAccountUnavailable
        }
    }

    // MARK: - Listings (Fetch / Create / Update / Reserve / Delete)

    /// Fetches active nearby listings within `radiusKm` of `center`, newest updated first.
    func fetchListings(near center: CLLocation, radiusKm: Double, limit: Int = 40) async throws -> [Listing] {
        let radiusMeters = max(1000, radiusKm * 1000.0)
        // Native CloudKit geo-predicate (requires `location` field to be Queryable in CloudKit Dashboard)
        let predicate = NSPredicate(
            format: "distanceToLocation:fromLocation:(location, %@) < %f",
            center,
            radiusMeters
        )
        let query = CKQuery(recordType: RecordType.listing, predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "lastUpdatedAt", ascending: false)]

        let (results, _) = try await publicDB.records(matching: query, resultsLimit: limit)
        var parsed: [Listing] = []
        for (_, result) in results {
            if case .success(let record) = result, let listing = mapListing(from: record) {
                parsed.append(listing)
            }
        }
        return parsed
    }

    /// Fetches specific listings by UUID (used so active chats remain visible even outside current km radius).
    func fetchListings(byIDs ids: [UUID]) async throws -> [Listing] {
        guard !ids.isEmpty else { return [] }
        let recordIDs = ids.map { CKRecord.ID(recordName: $0.uuidString) }
        let results = try await publicDB.records(for: recordIDs)
        var parsed: [Listing] = []
        for (_, result) in results {
            if case .success(let record) = result, let listing = mapListing(from: record) {
                parsed.append(listing)
            }
        }
        return parsed
    }

    /// Fetches all listings posted by the current anonymous user (for "Meine Funde").
    func fetchListings(byOwnerID ownerID: String) async throws -> [Listing] {
        let predicate = NSPredicate(format: "ownerID == %@", ownerID)
        let query = CKQuery(recordType: RecordType.listing, predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]

        let (results, _) = try await publicDB.records(matching: query, resultsLimit: 50)
        var parsed: [Listing] = []
        for (_, result) in results {
            if case .success(let record) = result, let listing = mapListing(from: record) {
                parsed.append(listing)
            }
        }
        return parsed
    }

    func createListing(_ listing: Listing) async throws -> Listing {
        try await requireWriteAccess()
        guard let photoURL = listing.media.localFileURL else {
            throw CloudKitError.missingPhotoFile
        }

        let recordID = CKRecord.ID(recordName: listing.id.uuidString)
        let record = CKRecord(recordType: RecordType.listing, recordID: recordID)
        record["ownerID"] = listing.ownerAnonymousID as CKRecordValue
        record["mode"] = listing.mode.rawValue as CKRecordValue
        record["status"] = listing.status.rawValue as CKRecordValue
        record["location"] = listing.address.location
        record["street"] = listing.address.street as CKRecordValue
        record["houseNumber"] = listing.address.houseNumber as CKRecordValue
        record["postalCode"] = listing.address.postalCode as CKRecordValue
        record["city"] = listing.address.city as CKRecordValue
        record["photo"] = CKAsset(fileURL: photoURL)
        record["createdAt"] = listing.createdAt as CKRecordValue
        record["lastUpdatedAt"] = listing.lastUpdatedAt as CKRecordValue
        record["updateCount"] = Int64(listing.updateCount) as CKRecordValue
        if let reservedFor = listing.reservedForUserID {
            record["reservedForUserID"] = reservedFor as CKRecordValue
        }

        let saved = try await publicDB.save(record)
        return mapListing(from: saved) ?? listing
    }

    /// Street Mode: "Kalanları Çek" — replaces the CKAsset photo and increments updateCount.
    func updateListingPhoto(listingID: UUID, newPhotoURL: URL) async throws -> Listing {
        try await requireWriteAccess()
        let recordID = CKRecord.ID(recordName: listingID.uuidString)
        let record = try await publicDB.record(for: recordID)
        let prevCount = (record["updateCount"] as? Int64) ?? 0
        record["photo"] = CKAsset(fileURL: newPhotoURL)
        record["lastUpdatedAt"] = Date() as CKRecordValue
        record["updateCount"] = (prevCount + 1) as CKRecordValue

        let saved = try await publicDB.save(record)
        guard let updated = mapListing(from: saved) else {
            throw CloudKitError.recordNotFound
        }
        return updated
    }

    /// Refreshes `lastUpdatedAt` when someone confirms "Still there" from lock-screen notification.
    func touchListingTimestamp(listingID: UUID) async throws {
        try await requireWriteAccess()
        let recordID = CKRecord.ID(recordName: listingID.uuidString)
        let record = try await publicDB.record(for: recordID)
        record["lastUpdatedAt"] = Date() as CKRecordValue
        _ = try await publicDB.save(record)
    }

    /// Home Mode: Owner toggles reservation state.
    func updateListingStatus(listingID: UUID, status: ListingStatus, reservedForUserID: String?) async throws {
        try await requireWriteAccess()
        let recordID = CKRecord.ID(recordName: listingID.uuidString)
        let record = try await publicDB.record(for: recordID)
        record["status"] = status.rawValue as CKRecordValue
        record["reservedForUserID"] = reservedForUserID as CKRecordValue?
        _ = try await publicDB.save(record)
    }

    /// Deletes the listing (freeing its CKAsset photo storage!) and purges any anonymous chats for it.
    func deleteListingAndChats(listingID: UUID) async throws {
        try await requireWriteAccess()
        let recordID = CKRecord.ID(recordName: listingID.uuidString)
        _ = try? await publicDB.deleteRecord(withID: recordID)

        // Clean up all cached photo versions (`<uuid>_<updateCount>.jpg`) on device
        if let files = try? FileManager.default.contentsOfDirectory(at: photoCacheDir, includingPropertiesForKeys: nil) {
            let prefix = "\(listingID.uuidString)"
            for file in files where file.lastPathComponent.hasPrefix(prefix) {
                try? FileManager.default.removeItem(at: file)
            }
        }

        // Cascade-delete associated threads & messages
        let threadPredicate = NSPredicate(format: "listingRecordName == %@", listingID.uuidString)
        let threadQuery = CKQuery(recordType: RecordType.chatThread, predicate: threadPredicate)
        if let (threadResults, _) = try? await publicDB.records(matching: threadQuery, resultsLimit: 50) {
            for (tID, _) in threadResults {
                let msgPredicate = NSPredicate(format: "threadRecordName == %@", tID.recordName)
                let msgQuery = CKQuery(recordType: RecordType.chatMessage, predicate: msgPredicate)
                if let (msgResults, _) = try? await publicDB.records(matching: msgQuery, resultsLimit: 100) {
                    for (mID, _) in msgResults {
                        _ = try? await publicDB.deleteRecord(withID: mID)
                    }
                }
                _ = try? await publicDB.deleteRecord(withID: tID)
            }
        }
    }

    // MARK: - Anonymous Chat (Threads & Messages)

    func fetchThreads(forUserID userID: String) async throws -> [ChatThread] {
        // Fetch threads where user is either owner OR seeker
        async let asOwner = queryThreads(predicate: NSPredicate(format: "ownerID == %@", userID))
        async let asSeeker = queryThreads(predicate: NSPredicate(format: "seekerID == %@", userID))

        let combined = (try await asOwner) + (try await asSeeker)
        var byID: [UUID: ChatThread] = [:]
        for t in combined {
            byID[t.id] = t
        }
        return Array(byID.values).sorted { $0.updatedAt > $1.updatedAt }
    }

    private func queryThreads(predicate: NSPredicate) async throws -> [ChatThread] {
        let query = CKQuery(recordType: RecordType.chatThread, predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        let (results, _) = try await publicDB.records(matching: query, resultsLimit: 50)
        var threads: [ChatThread] = []
        for (_, result) in results {
            if case .success(let record) = result, let thread = mapThread(from: record) {
                threads.append(thread)
            }
        }
        return threads
    }

    func saveThread(_ thread: ChatThread) async throws {
        try await requireWriteAccess()
        let recordID = CKRecord.ID(recordName: thread.id.uuidString)
        let record = CKRecord(recordType: RecordType.chatThread, recordID: recordID)
        record["listingRecordName"] = thread.listingID.uuidString as CKRecordValue
        record["ownerID"] = thread.ownerAnonymousID as CKRecordValue
        record["seekerID"] = thread.seekerAnonymousID as CKRecordValue
        record["seekerBadgeNumber"] = Int64(thread.seekerBadgeNumber) as CKRecordValue
        record["lastMessageText"] = thread.lastMessageText as CKRecordValue
        record["updatedAt"] = thread.updatedAt as CKRecordValue
        _ = try await publicDB.save(record)
    }

    func fetchMessages(forThreadID threadID: UUID) async throws -> [ChatMessage] {
        let predicate = NSPredicate(format: "threadRecordName == %@", threadID.uuidString)
        let query = CKQuery(recordType: RecordType.chatMessage, predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "sentAt", ascending: true)]
        let (results, _) = try await publicDB.records(matching: query, resultsLimit: 200)
        var messages: [ChatMessage] = []
        for (_, result) in results {
            if case .success(let record) = result, let msg = mapMessage(from: record) {
                messages.append(msg)
            }
        }
        return messages.sorted { $0.sentAt < $1.sentAt }
    }

    func sendMessage(_ message: ChatMessage, in thread: ChatThread) async throws {
        try await requireWriteAccess()
        let msgRecordID = CKRecord.ID(recordName: message.id.uuidString)
        let msgRecord = CKRecord(recordType: RecordType.chatMessage, recordID: msgRecordID)
        msgRecord["threadRecordName"] = thread.id.uuidString as CKRecordValue
        msgRecord["senderID"] = message.senderAnonymousID as CKRecordValue
        msgRecord["recipientID"] = thread.otherParticipantID(for: message.senderAnonymousID) as CKRecordValue
        msgRecord["text"] = message.text as CKRecordValue
        msgRecord["sentAt"] = message.sentAt as CKRecordValue
        msgRecord["isAddressShare"] = Int64(message.isAddressShare ? 1 : 0) as CKRecordValue
        _ = try await publicDB.save(msgRecord)

        // Update thread summary timestamp & preview
        let threadRecordID = CKRecord.ID(recordName: thread.id.uuidString)
        if let existing = try? await publicDB.record(for: threadRecordID) {
            existing["lastMessageText"] = message.text as CKRecordValue
            existing["updatedAt"] = message.sentAt as CKRecordValue
            _ = try? await publicDB.save(existing)
        } else {
            var copy = thread
            copy.updatedAt = message.sentAt
            try? await saveThread(copy)
        }
    }

    // MARK: - Push Notification Subscription for Incoming Anonymous Messages

    func ensureChatPushSubscription(forUserID userID: String) async {
        guard await checkAccountAvailable() else { return }
        let subID = "chat-msg-\(userID)"
        let predicate = NSPredicate(format: "recipientID == %@", userID)
        let sub = CKQuerySubscription(
            recordType: RecordType.chatMessage,
            predicate: predicate,
            subscriptionID: subID,
            options: [.firesOnRecordCreation]
        )
        let info = CKSubscription.NotificationInfo()
        info.title = "Verschenken"
        info.alertBody = "💬"
        info.soundName = "default"
        info.shouldSendContentAvailable = true
        sub.notificationInfo = info

        _ = try? await publicDB.save(sub)
    }

    // MARK: - Moderation (App Store Guideline 1.2)

    func submitContentReport(listingID: UUID, reporterID: String) async {
        guard await checkAccountAvailable() else { return }
        let record = CKRecord(recordType: RecordType.contentReport)
        record["listingRecordName"] = listingID.uuidString as CKRecordValue
        record["reporterID"] = reporterID as CKRecordValue
        record["reportedAt"] = Date() as CKRecordValue
        _ = try? await publicDB.save(record)
    }

    // MARK: - Record Mapping & Local Photo Disk Caching

    private func mapListing(from record: CKRecord) -> Listing? {
        guard let uuid = UUID(uuidString: record.recordID.recordName),
              let ownerID = record["ownerID"] as? String,
              let rawMode = record["mode"] as? String,
              let mode = ListingMode(rawValue: rawMode),
              let rawStatus = record["status"] as? String,
              let status = ListingStatus(rawValue: rawStatus),
              let location = record["location"] as? CLLocation else {
            return nil
        }

        let createdAt = (record["createdAt"] as? Date) ?? record.creationDate ?? Date()
        let lastUpdatedAt = (record["lastUpdatedAt"] as? Date) ?? createdAt
        let updateCount = Int((record["updateCount"] as? Int64) ?? 0)
        let reservedFor = record["reservedForUserID"] as? String

        var cachedPhotoURL: URL? = nil
        if let asset = record["photo"] as? CKAsset, let assetURL = asset.fileURL {
            let dest = photoCacheDir.appendingPathComponent("\(uuid.uuidString)_\(updateCount).jpg")
            if !FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.copyItem(at: assetURL, to: dest)
            }
            cachedPhotoURL = dest
        }

        let address = AddressInfo(
            street: (record["street"] as? String) ?? "",
            houseNumber: (record["houseNumber"] as? String) ?? "",
            postalCode: (record["postalCode"] as? String) ?? "",
            city: (record["city"] as? String) ?? "",
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )

        return Listing(
            id: uuid,
            ownerAnonymousID: ownerID,
            mode: mode,
            status: status,
            media: ListingMedia(localFileURL: cachedPhotoURL),
            address: address,
            createdAt: createdAt,
            lastUpdatedAt: lastUpdatedAt,
            updateCount: updateCount,
            reservedForUserID: reservedFor
        )
    }

    private func mapThread(from record: CKRecord) -> ChatThread? {
        guard let uuid = UUID(uuidString: record.recordID.recordName),
              let listingName = record["listingRecordName"] as? String,
              let listingUUID = UUID(uuidString: listingName),
              let ownerID = record["ownerID"] as? String,
              let seekerID = record["seekerID"] as? String else {
            return nil
        }
        let badge = Int((record["seekerBadgeNumber"] as? Int64) ?? 1)
        let updatedAt = (record["updatedAt"] as? Date) ?? record.modificationDate ?? Date()
        let preview = (record["lastMessageText"] as? String) ?? ""
        let placeholderMsg: [ChatMessage] = preview.isEmpty ? [] : [
            ChatMessage(senderAnonymousID: ownerID, text: preview, sentAt: updatedAt)
        ]

        return ChatThread(
            id: uuid,
            listingID: listingUUID,
            ownerAnonymousID: ownerID,
            seekerAnonymousID: seekerID,
            seekerBadgeNumber: badge,
            messages: placeholderMsg,
            updatedAt: updatedAt
        )
    }

    private func mapMessage(from record: CKRecord) -> ChatMessage? {
        guard let uuid = UUID(uuidString: record.recordID.recordName),
              let senderID = record["senderID"] as? String,
              let text = record["text"] as? String else {
            return nil
        }
        let sentAt = (record["sentAt"] as? Date) ?? record.creationDate ?? Date()
        let isAddr = ((record["isAddressShare"] as? Int64) ?? 0) == 1
        return ChatMessage(
            id: uuid,
            senderAnonymousID: senderID,
            text: text,
            sentAt: sentAt,
            isAddressShare: isAddr
        )
    }
}
