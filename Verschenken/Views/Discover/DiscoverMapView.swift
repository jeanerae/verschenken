import MapKit
import SwiftUI

struct DiscoverMapView: View {
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var l10n: L10n

    let listings: [Listing]
    let onOpenDetail: (Listing) -> Void
    let onOpenFinder: (Listing) -> Void
    let onOpenChat: (Listing) -> Void

    @State private var position: MapCameraPosition = .automatic
    @State private var selectedPinListing: Listing?

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(position: $position) {
                // User dot
                UserAnnotation()

                // Burgundy dartboard radar ring matching selected km radius
                MapCircle(
                    center: locationManager.userLocation.coordinate,
                    radius: store.selectedRadiusKm * 1000
                )
                .foregroundStyle(AppTheme.ochre.opacity(0.14))
                .stroke(AppTheme.burgundy.opacity(0.65), lineWidth: 2.2)

                // Listing pins
                ForEach(listings) { item in
                    Annotation(
                        item.isStreet ? item.address.streetAndNumber : item.address.postalAndCity,
                        coordinate: displayCoordinate(for: item)
                    ) {
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                selectedPinListing = item
                            }
                        } label: {
                            pinBadge(for: item, isSelected: selectedPinListing?.id == item.id)
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .onAppear {
                updateCameraForRadius()
            }
            .onChange(of: store.selectedRadiusKm) { _, _ in
                updateCameraForRadius()
            }

            if let item = selectedPinListing {
                mapPreviewCard(for: item)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    /// Slightly obscures pin coordinate (~80m deterministic jitter) for Home listings to protect privacy
    private func displayCoordinate(for listing: Listing) -> CLLocationCoordinate2D {
        guard listing.isHome else { return listing.address.coordinate }
        let hash = abs(listing.id.uuidString.hashValue)
        let latOffset = (Double(hash % 100) - 50.0) * 0.000014
        let lonOffset = (Double((hash / 100) % 100) - 50.0) * 0.000018
        return CLLocationCoordinate2D(
            latitude: listing.address.latitude + latOffset,
            longitude: listing.address.longitude + lonOffset
        )
    }

    private func pinBadge(for item: Listing, isSelected: Bool) -> some View {
        ZStack {
            Circle()
                .fill(item.isStreet ? AppTheme.ochreBright : AppTheme.burgundy)
                .frame(width: isSelected ? 46 : 36, height: isSelected ? 46 : 36)
                .overlay(
                    Circle()
                        .stroke(item.isStreet ? AppTheme.burgundy : AppTheme.ochreBright, lineWidth: isSelected ? 3.5 : 2.5)
                )
                .shadow(color: AppTheme.burgundyDeep.opacity(0.32), radius: 5, y: 3)

            Image(systemName: item.isStreet ? "shippingbox.fill" : "house.fill")
                .font(.system(size: isSelected ? 18 : 14, weight: .bold))
                .foregroundStyle(item.isStreet ? AppTheme.onOchre : AppTheme.onAccent)
        }
        .animation(.spring(response: 0.22), value: isSelected)
    }

    private func mapPreviewCard(for item: Listing) -> some View {
        HStack(spacing: 12) {
            ListingMediaView(media: item.media, aspectRatio: 1, cornerRadius: 14)
                .frame(width: 78, height: 78)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.isStreet ? l10n.modeStreetShort : l10n.modeHomeShort)
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(item.isStreet ? AppTheme.onOchre : AppTheme.onAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(item.isStreet ? AppTheme.ochreBright : AppTheme.burgundy))

                    Text(l10n.formattedDistance(locationManager.distanceMeters(to: item), approximate: item.isHome))
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.brandText)
                }

                Text(item.isStreet ? item.address.streetAndNumber : item.address.postalAndCity)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                    .lineLimit(1)

                Text(item.isStreet ? item.address.postalAndCity : l10n.exactAddressInChat)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(AppTheme.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            VStack(spacing: 8) {
                Button {
                    if item.isStreet {
                        onOpenFinder(item)
                    } else {
                        onOpenChat(item)
                    }
                } label: {
                    Image(systemName: item.isStreet ? "location.north.circle.fill" : "bubble.left.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(AppTheme.onAccent)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(AppTheme.burgundy))
                }

                Button {
                    selectedPinListing = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppTheme.inkSecondary)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(AppTheme.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(AppTheme.borderStroke, lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.28), radius: 12, y: 6)
        )
        .onTapGesture {
            onOpenDetail(item)
        }
    }

    private func updateCameraForRadius() {
        let spanMeters = max(1400, store.selectedRadiusKm * 2400)
        let region = MKCoordinateRegion(
            center: locationManager.userLocation.coordinate,
            latitudinalMeters: spanMeters,
            longitudinalMeters: spanMeters
        )
        position = .region(region)
    }
}
