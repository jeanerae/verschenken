import CoreLocation
import Foundation
import MapKit
import SwiftUI

/// Handles live GPS location, compass heading for the AirTag-style Finder,
/// reverse geocoding ("Konumumu Bul"), 100m pickup proximity checks, and
/// geofence exit tracking to remind users who leave a street item without updating it.
@MainActor
final class LocationManager: NSObject, ObservableObject {
    static let shared = LocationManager()

    /// Default fallback in Berlin Prenzlauer Berg (used in Simulator when no GPS location is set)
    static let defaultBerlinCoordinate = CLLocationCoordinate2D(latitude: 52.5388, longitude: 13.4126)

    /// Distance threshold (meters) within which a user can mark a street item as picked up / updated
    static let pickupUnlockRadiusMeters: Double = 100.0
    /// Distance threshold (meters) where AirTag Finder switches to "You're right here! Look around"
    static let finderArrivedThresholdMeters: Double = 15.0

    @Published var userLocation: CLLocation
    @Published var headingDegrees: Double = 0
    @Published var authorizationStatus: CLAuthorizationStatus
    @Published var horizontalAccuracyMeters: Double = 6.0
    @Published var isLocatingAddress: Bool = false

    /// Tracked street listings the user navigated to (listingID -> address label)
    @Published var trackedStreetListings: [UUID: String] = [:]

    @Published var hasReceivedRealGPS: Bool = false

    /// Called once when the device locks onto a real GPS position to fetch nearby CloudKit listings
    var onFirstRealLocation: ((CLLocation) -> Void)?

    var onGeofenceExit: ((UUID, String) -> Void)?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()

    override private init() {
        self.userLocation = CLLocation(
            latitude: Self.defaultBerlinCoordinate.latitude,
            longitude: Self.defaultBerlinCoordinate.longitude
        )
        self.authorizationStatus = manager.authorizationStatus
        super.init()

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 3
        manager.headingFilter = 2
    }

    func requestPermissionAndStart() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            startUpdating()
        default:
            break
        }
    }

    func requestAlwaysIfNeededForGeofence() {
        if manager.authorizationStatus == .authorizedWhenInUse {
            manager.requestAlwaysAuthorization()
        } else if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    func startUpdating() {
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
    }

    func stopHeadingUpdatesIfIdle() {
        if CLLocationManager.headingAvailable() {
            manager.stopUpdatingHeading()
        }
    }

    // MARK: - Distance & Bearing (for Discover, 100m Gate & AirTag Finder)

    func distanceMeters(to listing: Listing) -> Double {
        userLocation.distance(from: listing.address.location)
    }

    func canMarkPickedUp(listing: Listing, currentUserID: String) -> Bool {
        if listing.ownerAnonymousID == currentUserID {
            return true
        }
        guard listing.isStreet else { return false }
        return distanceMeters(to: listing) <= Self.pickupUnlockRadiusMeters
    }

    /// Bearing in degrees (0 = North, 90 = East, 180 = South, 270 = West)
    func bearingDegrees(to destination: CLLocationCoordinate2D) -> Double {
        let lat1 = userLocation.coordinate.latitude * .pi / 180
        let lon1 = userLocation.coordinate.longitude * .pi / 180
        let lat2 = destination.latitude * .pi / 180
        let lon2 = destination.longitude * .pi / 180

        let dLon = lon2 - lon1
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        var radians = atan2(y, x)
        if radians < 0 { radians += 2 * .pi }
        return radians * 180 / .pi
    }

    /// Relative arrow rotation angle taking iPhone compass heading into account
    func relativeArrowAngle(to destination: CLLocationCoordinate2D) -> Double {
        let bearing = bearingDegrees(to: destination)
        var delta = bearing - headingDegrees
        while delta < -180 { delta += 360 }
        while delta > 180 { delta -= 360 }
        return delta
    }

    // MARK: - Reverse Geocoding ("Konumumu Bul")

    func reverseGeocodeCurrentLocation() async -> AddressInfo {
        isLocatingAddress = true
        defer { isLocatingAddress = false }

        let coord = userLocation.coordinate
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(userLocation)
            if let place = placemarks.first {
                return AddressInfo(
                    street: place.thoroughfare ?? "Kastanienallee",
                    houseNumber: place.subThoroughfare ?? "42",
                    postalCode: place.postalCode ?? "10435",
                    city: place.locality ?? "Berlin",
                    latitude: coord.latitude,
                    longitude: coord.longitude
                )
            }
        } catch {
            // Graceful fallback when offline or in Simulator without network geocode
        }

        return AddressInfo(
            street: "Kastanienallee",
            houseNumber: "42",
            postalCode: "10435",
            city: "Berlin",
            latitude: coord.latitude,
            longitude: coord.longitude
        )
    }

    /// Forward geocodes manually edited street / house number / PLZ / city into coordinates
    func forwardGeocode(_ draft: AddressInfo) async -> AddressInfo {
        let query = "\(draft.street) \(draft.houseNumber), \(draft.postalCode) \(draft.city)"
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return draft }

        do {
            let placemarks = try await geocoder.geocodeAddressString(query)
            if let loc = placemarks.first?.location {
                var updated = draft
                updated.latitude = loc.coordinate.latitude
                updated.longitude = loc.coordinate.longitude
                return updated
            }
        } catch {
            // Keep current coordinates if forward geocoding is unavailable
        }
        return draft
    }

    // MARK: - Geofence Exit Tracking (Remind when walking away from a street item)

    func startTrackingStreetPickup(for listing: Listing) {
        guard listing.isStreet else { return }
        trackedStreetListings[listing.id] = listing.address.streetAndNumber

        // Register real iOS geofence region if available & authorized
        if CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) {
            let region = CLCircularRegion(
                center: listing.address.coordinate,
                radius: 120,
                identifier: listing.id.uuidString
            )
            region.notifyOnEntry = true
            region.notifyOnExit = true
            manager.startMonitoring(for: region)
        }

        // Also schedule a smart time-based fallback reminder (works even without "Always" permission)
        let dist = distanceMeters(to: listing)
        let estimatedWalkSeconds = max(600, min(2400, (dist / 1.3) + 480))
        NotificationManager.shared.scheduleFallbackPickupReminder(
            listingID: listing.id,
            addressLabel: listing.address.streetAndNumber,
            delaySeconds: estimatedWalkSeconds
        )
    }

    func stopTrackingStreetPickup(for listingID: UUID) {
        trackedStreetListings.removeValue(forKey: listingID)

        for region in manager.monitoredRegions where region.identifier == listingID.uuidString {
            manager.stopMonitoring(for: region)
        }
        NotificationManager.shared.cancelReminders(for: listingID)
    }

    func openInAppleMaps(listing: Listing) {
        startTrackingStreetPickup(for: listing)
        let placemark = MKPlacemark(coordinate: listing.address.coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = listing.address.streetAndNumber.isEmpty
            ? "Verschenken"
            : listing.address.streetAndNumber
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking
        ])
    }
}

// MARK: - CLLocationManagerDelegate
extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.startUpdating()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            self.userLocation = latest
            self.horizontalAccuracyMeters = max(2, latest.horizontalAccuracy)
            if !self.hasReceivedRealGPS {
                self.hasReceivedRealGPS = true
                self.onFirstRealLocation?(latest)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in
            self.headingDegrees = heading
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard let uuid = UUID(uuidString: region.identifier) else { return }
        Task { @MainActor in
            guard let address = self.trackedStreetListings[uuid] else { return }
            NotificationManager.shared.sendImmediateExitReminder(listingID: uuid, addressLabel: address)
            self.onGeofenceExit?(uuid, address)
        }
    }
}
