import SwiftUI
import UIKit

final class VerschenkenAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Register for CloudKit silent/push notifications for incoming anonymous messages
        application.registerForRemoteNotifications()
        return true
    }
}

@main
struct VerschenkenApp: App {
    @UIApplicationDelegateAdaptor(VerschenkenAppDelegate.self) private var appDelegate

    @StateObject private var store = VerschenkenStore()
    @StateObject private var locationManager = LocationManager.shared
    @StateObject private var notificationManager = NotificationManager.shared
    @StateObject private var l10n = L10n.shared

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
                .environmentObject(locationManager)
                .environmentObject(notificationManager)
                .environmentObject(l10n)
                .tint(AppTheme.ochre)
                .onAppear {
                    locationManager.requestPermissionAndStart()
                    notificationManager.requestPermissionAndRegisterCategories()
                }
        }
    }
}
