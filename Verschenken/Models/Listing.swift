import CoreLocation
import Foundation
import UIKit

enum ListingMode: String, Codable, CaseIterable, Identifiable {
    case street
    case home

    var id: String { rawValue }
}

enum ListingStatus: String, Codable {
    case active
    case reserved
    case pickedUp
}

struct ListingMedia: Equatable, Hashable {
    /// Built-in asset image name (for bundled sample photos)
    var assetName: String?
    /// Local file URL for user-captured compressed JPEG photo
    var localFileURL: URL?

    var uiImage: UIImage? {
        if let url = localFileURL {
            return UIImage(contentsOfFile: url.path)
        }
        if let assetName {
            return UIImage(named: assetName)
        }
        return nil
    }
}

struct AddressInfo: Equatable, Hashable, Codable {
    var street: String
    var houseNumber: String
    var postalCode: String
    var city: String
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    /// Full street address shown for street finds (e.g. "Kastanienallee 42, 10435 Berlin")
    var fullStreetLine: String {
        let streetPart = [street, houseNumber]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let cityPart = [postalCode, city]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        if streetPart.isEmpty { return cityPart }
        if cityPart.isEmpty { return streetPart }
        return "\(streetPart) · \(cityPart)"
    }

    /// Street + house number only
    var streetAndNumber: String {
        [street, houseNumber]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Privacy-safe area line for indoor ("Evde") listings (no house number!)
    var privacySafeLine: String {
        let cityPart = [postalCode, city]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !street.trimmingCharacters(in: .whitespaces).isEmpty {
            return "\(street) · \(cityPart)"
        }
        return cityPart
    }

    /// Privacy-safe city/PLZ only
    var postalAndCity: String {
        [postalCode, city]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

struct Listing: Identifiable, Equatable, Hashable {
    let id: UUID
    let ownerAnonymousID: String
    var mode: ListingMode
    var status: ListingStatus
    var media: ListingMedia
    var address: AddressInfo
    var createdAt: Date
    var lastUpdatedAt: Date
    /// Number of times someone updated the listing via "Kalanları Çek"
    var updateCount: Int
    /// Optional anonymous ID of the seeker who reserved this home item
    var reservedForUserID: String?

    var isStreet: Bool { mode == .street }
    var isHome: Bool { mode == .home }
    var isReserved: Bool { status == .reserved }

    /// Street listings auto-expire after 36h without updates; home listings after 7 days.
    var isExpired: Bool {
        let ttl: TimeInterval = isStreet ? 36 * 3600 : 7 * 24 * 3600
        return Date().timeIntervalSince(lastUpdatedAt) > ttl
    }
}
