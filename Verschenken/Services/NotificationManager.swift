import Foundation
import UserNotifications

/// Manages interactive lock-screen pickup reminders when a user leaves a street item's geofence.
@MainActor
final class NotificationManager: NSObject, ObservableObject {
    static let shared = NotificationManager()

    static let pickupCategoryID = "VERSCHENKEN_PICKUP_REMINDER"
    static let actionPickedUpID = "ACTION_PICKED_UP"
    static let actionUpdatePhotoID = "ACTION_UPDATE_REMAINING"
    static let actionStillThereID = "ACTION_STILL_THERE"

    @Published var permissionGranted = false
    /// When user taps "Kalanları Çek" on a notification, the app opens the update camera for this listing
    @Published var pendingUpdatePhotoListingID: UUID?

    var onActionPickedUp: ((UUID) -> Void)?
    var onActionStillThere: ((UUID) -> Void)?
    var onActionUpdateRemaining: ((UUID) -> Void)?

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestPermissionAndRegisterCategories() {
        registerCategories()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            Task { @MainActor in
                self.permissionGranted = granted
            }
        }
    }

    func registerCategories() {
        let l10n = L10n.shared
        let pickedUp = UNNotificationAction(
            identifier: Self.actionPickedUpID,
            title: l10n.notifActionPickedUp,
            options: [.destructive]
        )
        let updatePhoto = UNNotificationAction(
            identifier: Self.actionUpdatePhotoID,
            title: l10n.notifActionRemaining,
            options: [.foreground]
        )
        let stillThere = UNNotificationAction(
            identifier: Self.actionStillThereID,
            title: l10n.notifActionStillThere,
            options: []
        )

        let category = UNNotificationCategory(
            identifier: Self.pickupCategoryID,
            actions: [pickedUp, updatePhoto, stillThere],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    func sendImmediateExitReminder(listingID: UUID, addressLabel: String) {
        registerCategories()
        let l10n = L10n.shared
        let content = UNMutableNotificationContent()
        content.title = l10n.notifExitTitle
        content.body = l10n.notifExitBody(addressLabel)
        content.sound = .default
        content.categoryIdentifier = Self.pickupCategoryID
        content.userInfo = ["listingID": listingID.uuidString]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false)
        let request = UNNotificationRequest(
            identifier: "exit-\(listingID.uuidString)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }

    func scheduleFallbackPickupReminder(listingID: UUID, addressLabel: String, delaySeconds: TimeInterval) {
        registerCategories()
        let l10n = L10n.shared
        let content = UNMutableNotificationContent()
        content.title = l10n.notifExitTitle
        content.body = l10n.notifExitBody(addressLabel)
        content.sound = .default
        content.categoryIdentifier = Self.pickupCategoryID
        content.userInfo = ["listingID": listingID.uuidString]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, delaySeconds), repeats: false)
        let request = UNNotificationRequest(
            identifier: "fallback-\(listingID.uuidString)",
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }

    func cancelReminders(for listingID: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            "exit-\(listingID.uuidString)",
            "fallback-\(listingID.uuidString)"
        ])
    }
}

extension NotificationManager: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let rawID = userInfo["listingID"] as? String,
              let uuid = UUID(uuidString: rawID) else { return }

        let actionID = response.actionIdentifier
        await MainActor.run {
            switch actionID {
            case Self.actionPickedUpID:
                self.onActionPickedUp?(uuid)
            case Self.actionUpdatePhotoID:
                self.pendingUpdatePhotoListingID = uuid
                self.onActionUpdateRemaining?(uuid)
            case Self.actionStillThereID:
                self.onActionStillThere?(uuid)
            default:
                break
            }
        }
    }
}
