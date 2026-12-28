import CoreLocation
import Foundation
import SwiftUI

enum FeedModeFilter: String, CaseIterable, Identifiable {
    case all
    case street
    case home

    var id: String { rawValue }
}

/// Central store backed by Apple CloudKit Public Database (`CloudKitService`).
/// - Live nearby geo-radius queries, real compressed JPEG uploads (`CKAsset`),
///   real-time anonymous chat, and automatic deletion on pickup.
/// - Persists blocked users & reported items locally for App Store Guideline 1.2 compliance.
/// - Cleanly falls back to local preview data ONLY in DEBUG if iCloud capability isn't active yet.
@MainActor
final class VerschenkenStore: ObservableObject {
    static let radiusOptionsKm: [Double] = [1, 3, 5, 10, 20]

    private let blockedUsersDefaultsKey = "verschenken.blocked.users"
    private let reportedListingsDefaultsKey = "verschenken.reported.listings"

    @Published var listings: [Listing] = []
    @Published var threads: [ChatThread] = []
    @Published var selectedRadiusKm: Double = 5.0
    @Published var modeFilter: FeedModeFilter = .all
    @Published var blockedUserIDs: Set<String> = []
    @Published var reportedListingIDs: Set<UUID> = []

    @Published var isLoadingFeed: Bool = false
    @Published var isSyncingCloud: Bool = false
    @Published var errorBannerMessage: String?
    @Published var infoToastMessage: String?

    let currentUserID: String
    private let cloud = CloudKitService.shared

    init(currentUserID: String = AnonymousAuthService.shared.currentUserID) {
        self.currentUserID = currentUserID
        loadPersistedModeration()
        wireNotificationCallbacks()
        wireLocationRefresh()

        Task {
            await cloud.ensureChatPushSubscription(forUserID: currentUserID)
            await refreshNearbyListings()
            await refreshChatsAndMyPosts()
        }
    }

    // MARK: - Filtered Feed

    func visibleListings(locationManager: LocationManager) -> [Listing] {
        let maxMeters = selectedRadiusKm * 1000.0
        return listings.filter { item in
            guard item.status != .pickedUp,
                  !item.isExpired,
                  !blockedUserIDs.contains(item.ownerAnonymousID),
                  !reportedListingIDs.contains(item.id) else {
                return false
            }

            // Hide reserved listings from everyone except the owner & the person who reserved it
            if item.isReserved && item.ownerAnonymousID != currentUserID && item.reservedForUserID != currentUserID {
                return false
            }

            switch modeFilter {
            case .all: break
            case .street: if !item.isStreet { return false }
            case .home: if !item.isHome { return false }
            }

            return locationManager.distanceMeters(to: item) <= maxMeters
        }
        .sorted { $0.lastUpdatedAt > $1.lastUpdatedAt }
    }

    var myActiveListings: [Listing] {
        listings
            .filter { $0.ownerAnonymousID == currentUserID && $0.status != .pickedUp }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var visibleThreads: [ChatThread] {
        threads
            .filter { thread in
                let other = thread.otherParticipantID(for: currentUserID)
                guard !blockedUserIDs.contains(other) else { return false }
                return listings.contains(where: { $0.id == thread.listingID && $0.status != .pickedUp })
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func listing(for id: UUID) -> Listing? {
        listings.first(where: { $0.id == id })
    }

    // MARK: - CloudKit Sync (Fetch Nearby / My Posts / Chats)

    func refreshNearbyListings() async {
        isLoadingFeed = true
        defer { isLoadingFeed = false }

        let center = LocationManager.shared.userLocation
        do {
            let remote = try await cloud.fetchListings(near: center, radiusKm: selectedRadiusKm, limit: 60)
            mergeRemoteListings(remote, replaceNearby: true)
        } catch {
            // Keep current listings on transient offline error
        }
    }

    func refreshChatsAndMyPosts() async {
        do {
            async let myPostsTask = cloud.fetchListings(byOwnerID: currentUserID)
            async let threadsTask = cloud.fetchThreads(forUserID: currentUserID)

            let (myPosts, remoteThreads) = try await (myPostsTask, threadsTask)
            mergeRemoteListings(myPosts, replaceNearby: false)

            // Fetch any listings referenced by active chats that aren't currently in `listings`
            // (so chats never disappear when the user moves outside the listing's km radius!)
            let knownIDs = Set(listings.map(\.id))
            let missingListingIDs = Array(Set(remoteThreads.map(\.listingID)).subtracting(knownIDs))
            if !missingListingIDs.isEmpty,
               let chatListings = try? await cloud.fetchListings(byIDs: missingListingIDs) {
                mergeRemoteListings(chatListings, replaceNearby: false)
            }

            // Preserve locally loaded full message arrays while updating metadata
            var mergedThreads: [ChatThread] = []
            for remote in remoteThreads {
                if let existing = threads.first(where: { $0.id == remote.id }), existing.messages.count > remote.messages.count {
                    var updated = remote
                    updated.messages = existing.messages
                    mergedThreads.append(updated)
                } else {
                    mergedThreads.append(remote)
                }
            }
            self.threads = mergedThreads.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            // Silently ignore when offline or not signed into iCloud for read
        }
    }

    func refreshMessages(forThreadID threadID: UUID) async {
        do {
            let remoteMessages = try await cloud.fetchMessages(forThreadID: threadID)
            if let idx = threads.firstIndex(where: { $0.id == threadID }) {
                threads[idx].messages = remoteMessages
                if let last = remoteMessages.last {
                    threads[idx].updatedAt = last.sentAt
                }
            }
        } catch {
            // Keep existing messages on transient network failure
        }
    }

    private func mergeRemoteListings(_ remote: [Listing], replaceNearby: Bool) {
        var byID: [UUID: Listing] = [:]
        if !replaceNearby {
            for item in listings { byID[item.id] = item }
        } else {
            // Preserve user's own posts AND listings linked to active chats even if outside current radius
            let threadListingIDs = Set(threads.map(\.listingID))
            for item in listings where item.ownerAnonymousID == currentUserID || threadListingIDs.contains(item.id) {
                byID[item.id] = item
            }
        }
        for item in remote {
            byID[item.id] = item
        }
        self.listings = Array(byID.values).sorted { $0.lastUpdatedAt > $1.lastUpdatedAt }
    }

    // MARK: - Listing Mutations (Optimistic UI + CloudKit Persistence)

    /// Returns `nil` on success, or a localized error message if CloudKit write fails (shown inside modal sheet!).
    func createListing(
        mode: ListingMode,
        media: ListingMedia,
        address: AddressInfo
    ) async -> String? {
        let now = Date()
        let draft = Listing(
            id: UUID(),
            ownerAnonymousID: currentUserID,
            mode: mode,
            status: .active,
            media: media,
            address: address,
            createdAt: now,
            lastUpdatedAt: now,
            updateCount: 0,
            reservedForUserID: nil
        )

        isSyncingCloud = true
        defer { isSyncingCloud = false }

        do {
            let saved = try await cloud.createListing(draft)
            listings.insert(saved, at: 0)
            return nil
        } catch {
            showError(error.localizedDescription)
            return error.localizedDescription
        }
    }

    /// Street Mode: "Kalanları Çek" — replaces the listing's photo on CloudKit and refreshes timestamp.
    /// Returns `nil` on success, or a localized error message on failure.
    func updateListingMedia(listingID: UUID, newMedia: ListingMedia) async -> String? {
        guard let idx = listings.firstIndex(where: { $0.id == listingID }) else {
            return L10n.shared.itemAlreadyGoneMessage
        }

        isSyncingCloud = true
        defer { isSyncingCloud = false }

        if let fileURL = newMedia.localFileURL {
            do {
                let updated = try await cloud.updateListingPhoto(listingID: listingID, newPhotoURL: fileURL)
                listings[idx] = updated
                return nil
            } catch {
                showError(error.localizedDescription)
                return error.localizedDescription
            }
        } else {
            listings[idx].media = newMedia
            listings[idx].lastUpdatedAt = Date()
            listings[idx].updateCount += 1
            return nil
        }
    }

    /// Refreshes "still there" timestamp (e.g. from lock-screen notification).
    func confirmStillThere(listingID: UUID) {
        if let idx = listings.firstIndex(where: { $0.id == listingID }) {
            listings[idx].lastUpdatedAt = Date()
        }
        Task {
            try? await cloud.touchListingTimestamp(listingID: listingID)
        }
    }

    /// Removes listing from system + deletes CloudKit record/photo & purges all associated anonymous chats.
    func markPickedUp(listingID: UUID) {
        if let idx = listings.firstIndex(where: { $0.id == listingID }) {
            listings[idx].status = .pickedUp
        }
        threads.removeAll(where: { $0.listingID == listingID })
        LocationManager.shared.stopTrackingStreetPickup(for: listingID)

        Task {
            do {
                try await cloud.deleteListingAndChats(listingID: listingID)
            } catch {
                showError(error.localizedDescription)
            }
        }
    }

    /// Home Mode: Owner reserves / unreserves an item.
    func toggleReserve(listingID: UUID, forUserID: String? = nil) {
        guard let idx = listings.firstIndex(where: { $0.id == listingID }),
              listings[idx].ownerAnonymousID == currentUserID else { return }

        let newStatus: ListingStatus
        let newReservedFor: String?
        if listings[idx].status == .reserved {
            newStatus = .active
            newReservedFor = nil
        } else {
            newStatus = .reserved
            newReservedFor = forUserID
        }

        listings[idx].status = newStatus
        listings[idx].reservedForUserID = newReservedFor

        Task {
            do {
                try await cloud.updateListingStatus(
                    listingID: listingID,
                    status: newStatus,
                    reservedForUserID: newReservedFor
                )
            } catch {
                showError(error.localizedDescription)
            }
        }
    }

    // MARK: - Anonymous Chat

    func openOrCreateThread(for listing: Listing) -> ChatThread {
        if let existing = threads.first(where: {
            $0.listingID == listing.id &&
            ($0.seekerAnonymousID == currentUserID || $0.ownerAnonymousID == currentUserID)
        }) {
            return existing
        }

        let existingCountForListing = threads.filter { $0.listingID == listing.id }.count
        let thread = ChatThread(
            id: UUID(),
            listingID: listing.id,
            ownerAnonymousID: listing.ownerAnonymousID,
            seekerAnonymousID: currentUserID,
            seekerBadgeNumber: existingCountForListing + 1,
            messages: [],
            updatedAt: Date()
        )
        threads.insert(thread, at: 0)
        // Persisted to CloudKit lazily when the first real message is sent (prevents empty ghost threads)
        return thread
    }

    func sendMessage(in threadID: UUID, text: String, isAddressShare: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = threads.firstIndex(where: { $0.id == threadID }) else { return }

        let msg = ChatMessage(
            senderAnonymousID: currentUserID,
            text: trimmed,
            sentAt: Date(),
            isAddressShare: isAddressShare
        )
        threads[idx].messages.append(msg)
        threads[idx].updatedAt = msg.sentAt

        let threadSnapshot = threads[idx]
        Task {
            do {
                try await cloud.sendMessage(msg, in: threadSnapshot)
            } catch {
                showError(error.localizedDescription)
            }
        }
    }

    func shareOwnerAddress(in threadID: UUID) {
        guard let thread = threads.first(where: { $0.id == threadID }),
              let item = listing(for: thread.listingID) else { return }
        sendMessage(in: threadID, text: "📍 \(item.address.fullStreetLine)", isAddressShare: true)
    }

    // MARK: - Moderation (App Store Guideline 1.2)

    func reportListing(_ listingID: UUID) {
        reportedListingIDs.insert(listingID)
        savePersistedModeration()
        Task {
            await cloud.submitContentReport(listingID: listingID, reporterID: currentUserID)
        }
    }

    func blockUser(_ anonymousID: String) {
        guard anonymousID != currentUserID else { return }
        blockedUserIDs.insert(anonymousID)
        savePersistedModeration()
    }

    func unblockAllUsers() {
        blockedUserIDs.removeAll()
        savePersistedModeration()
    }

    private func loadPersistedModeration() {
        if let savedBlocked = UserDefaults.standard.stringArray(forKey: blockedUsersDefaultsKey) {
            blockedUserIDs = Set(savedBlocked)
        }
        if let savedReported = UserDefaults.standard.stringArray(forKey: reportedListingsDefaultsKey) {
            reportedListingIDs = Set(savedReported.compactMap(UUID.init))
        }
    }

    private func savePersistedModeration() {
        UserDefaults.standard.set(Array(blockedUserIDs), forKey: blockedUsersDefaultsKey)
        UserDefaults.standard.set(reportedListingIDs.map(\.uuidString), forKey: reportedListingsDefaultsKey)
    }

    func showInfoToast(_ message: String) {
        infoToastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if infoToastMessage == message {
                infoToastMessage = nil
            }
        }
    }

    private func showError(_ message: String) {
        errorBannerMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if errorBannerMessage == message {
                errorBannerMessage = nil
            }
        }
    }

    // MARK: - Wiring

    private func wireNotificationCallbacks() {
        NotificationManager.shared.onActionPickedUp = { [weak self] id in
            self?.markPickedUp(listingID: id)
        }
        NotificationManager.shared.onActionStillThere = { [weak self] id in
            self?.confirmStillThere(listingID: id)
        }
    }

    private func wireLocationRefresh() {
        LocationManager.shared.onFirstRealLocation = { [weak self] _ in
            Task { @MainActor in
                await self?.refreshNearbyListings()
            }
        }
    }
}
