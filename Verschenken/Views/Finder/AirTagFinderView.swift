import SwiftUI
import UIKit

/// AirTag-inspired GPS + Compass Finder for street ("Sokakta") listings.
/// - Far (> 60 m): Deep Burgundy radar with live rotating compass arrow & meter countdown
/// - Getting close (15–60 m): Transitions to Warm Dirty Ochre with rising haptic ticks
/// - Arrived (<= 15 m): Warm Earthy Green "You're right here!" view expanding the photo,
///   exact street & house number, and direct "Hepsi Alındı" / "Kalanları Çek" buttons.
struct AirTagFinderView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var l10n: L10n

    let listingID: UUID

    @State private var showUpdateRemainingCamera = false
    @State private var lastHapticBucket: Int = -1

    private var listing: Listing? {
        store.listing(for: listingID)
    }

    private var distanceMeters: Double {
        guard let item = listing else { return 0 }
        return locationManager.distanceMeters(to: item)
    }

    private var isArrived: Bool {
        distanceMeters <= LocationManager.finderArrivedThresholdMeters
    }

    private var isClose: Bool {
        distanceMeters <= 60 && !isArrived
    }

    private var backgroundGradient: LinearGradient {
        if isArrived {
            return AppTheme.finderArrivedGradient
        } else if isClose {
            return AppTheme.finderNearGradient
        } else {
            return AppTheme.finderFarGradient
        }
    }

    var body: some View {
        ZStack {
            backgroundGradient
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.45), value: isArrived)
                .animation(.easeInOut(duration: 0.45), value: isClose)

            if let item = listing {
                VStack(spacing: 16) {
                    topBar(item)

                    if isArrived {
                        arrivedVisualSection(item)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        radarCompassSection(item)
                            .transition(.opacity)
                    }

                    Spacer(minLength: 4)

                    // Active geofence exit reminder pill
                    HStack(spacing: 8) {
                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text(l10n.finderTrackingActive)
                            .font(.system(.caption2, design: .rounded, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(AppTheme.onAccent.opacity(0.92))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.black.opacity(0.22)))
                    .padding(.horizontal, 18)

                    // Direct pickup / update controls when within 100 m
                    if locationManager.canMarkPickedUp(listing: item, currentUserID: store.currentUserID) {
                        HStack(spacing: 10) {
                            Button {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                store.markPickedUp(listingID: item.id)
                                dismiss()
                            } label: {
                                Label(l10n.markAllPickedUp, systemImage: "checkmark.circle.fill")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(AppTheme.onOchre)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AppTheme.ochreBright))
                            }

                            Button {
                                showUpdateRemainingCamera = true
                            } label: {
                                Label(l10n.photoRemaining, systemImage: "camera.fill")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(AppTheme.onAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(.black.opacity(0.32))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                    .stroke(AppTheme.onAccent.opacity(0.4), lineWidth: 1.2)
                                            )
                                    )
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 16)
                .onAppear {
                    locationManager.startUpdating()
                    locationManager.startTrackingStreetPickup(for: item)
                }
                .onChange(of: Int(distanceMeters / 10)) { _, newBucket in
                    guard newBucket != lastHapticBucket else { return }
                    lastHapticBucket = newBucket
                    let style: UIImpactFeedbackGenerator.FeedbackStyle = isArrived ? .heavy : (isClose ? .medium : .light)
                    UIImpactFeedbackGenerator(style: style).impactOccurred()
                }
                .sheet(isPresented: $showUpdateRemainingCamera) {
                    CameraPostFlowView(updatingListingID: item.id)
                }
            }
        }
    }

    // MARK: - Top Bar
    private func topBar(_ item: Listing) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.finderTitle)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(AppTheme.ochreBright)
                Text(item.address.streetAndNumber)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(AppTheme.onAccent)
                Text(item.address.postalAndCity)
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(AppTheme.onAccent.opacity(0.82))
            }

            Spacer()

            Button {
                locationManager.openInAppleMaps(listing: item)
            } label: {
                Image(systemName: "map.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AppTheme.onAccent)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(.white.opacity(0.18)))
            }

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AppTheme.onAccent)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(.white.opacity(0.18)))
            }
        }
        .padding(.horizontal, 18)
    }

    // MARK: - Radar + Live Compass Arrow (> 15 m)
    private func radarCompassSection(_ item: Listing) -> some View {
        let arrowAngle = locationManager.relativeArrowAngle(to: item.address.coordinate)

        return VStack(spacing: 18) {
            ZStack {
                TargetRadarRingsView(
                    ringColor: AppTheme.ochreBright.opacity(0.45),
                    ringCount: 4,
                    lineWidth: 2.5,
                    animated: true
                )
                .frame(width: 260, height: 260)

                // Large AirTag-style rotating directional arrow
                Image(systemName: "arrow.up")
                    .font(.system(size: 108, weight: .black, design: .rounded))
                    .foregroundStyle(AppTheme.onAccent)
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
                    .rotationEffect(.degrees(arrowAngle))
                    .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.78), value: arrowAngle)
            }
            .padding(.top, 10)

            VStack(spacing: 4) {
                Text(distanceDisplayString)
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppTheme.onAccent)
                    .contentTransition(.numericText())

                Text(l10n.finderWalkTowardArrow)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(AppTheme.onAccent.opacity(0.88))

                Text("GPS ±\(Int(locationManager.horizontalAccuracyMeters)) m")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(AppTheme.onAccent.opacity(0.68))
                    .padding(.top, 2)
            }

            // Small thumbnail preview of what you're walking toward
            HStack(spacing: 10) {
                ListingMediaView(media: item.media, aspectRatio: 1, cornerRadius: 12)
                    .frame(width: 52, height: 52)
                Text(item.address.fullStreetLine)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(AppTheme.onAccent)
                    .lineLimit(2)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.black.opacity(0.22)))
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Arrived Mode (<= 15 m): Enlarged Photo + Exact Street Number
    private func arrivedVisualSection(_ item: Listing) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "eyes")
                    .font(.system(size: 24))
                Text(l10n.finderArrivedTitle)
                    .font(.system(.title2, design: .rounded, weight: .heavy))
            }
            .foregroundStyle(AppTheme.onAccent)

            Text(l10n.finderArrivedSubtitle)
                .font(.system(.caption, design: .rounded, weight: .semibold))
                .foregroundStyle(AppTheme.onAccent.opacity(0.9))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            ListingMediaView(media: item.media, aspectRatio: 4.0 / 4.2, cornerRadius: 22)
                .frame(maxHeight: 280)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(AppTheme.ochreBright, lineWidth: 3)
                )
                .padding(.horizontal, 28)

            Text("📍 \(item.address.streetAndNumber)")
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(AppTheme.onAccent)
        }
    }

    private var distanceDisplayString: String {
        if distanceMeters < 1000 {
            return "\(max(1, Int(distanceMeters.rounded()))) m"
        } else {
            return String(format: "%.1f km", distanceMeters / 1000.0)
        }
    }
}
