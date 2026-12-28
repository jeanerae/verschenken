import SwiftUI

struct ListingDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var l10n: L10n

    let listingID: UUID

    @State private var showFinder = false
    @State private var showUpdateRemainingCamera = false
    @State private var activeChatThread: ChatThread?
    @State private var showReportToast = false

    private var listing: Listing? {
        store.listing(for: listingID)
    }

    var body: some View {
        ZStack {
            AppTheme.backgroundGradient.ignoresSafeArea()

            if let item = listing, item.status != .pickedUp {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 16) {
                        mediaHero(item)
                        locationCard(item)
                        primaryActionsSection(item)

                        if item.isStreet {
                            streetProximityPickupCard(item)
                        } else if item.ownerAnonymousID == store.currentUserID {
                            homeOwnerControlsCard(item)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 40)
                }
                .navigationTitle(item.isStreet ? l10n.modeStreet : l10n.modeHome)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        moderationMenu(for: item)
                    }
                }
                .fullScreenCover(isPresented: $showFinder) {
                    AirTagFinderView(listingID: item.id)
                }
                .sheet(isPresented: $showUpdateRemainingCamera) {
                    CameraPostFlowView(updatingListingID: item.id)
                }
                .navigationDestination(item: $activeChatThread) { thread in
                    ChatDetailView(threadID: thread.id)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(AppTheme.arrivedGreen)
                    Text(l10n.markAllPickedUp)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.ink)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        dismiss()
                    }
                }
            }

            if showReportToast {
                VStack {
                    Spacer()
                    Text(l10n.reportedConfirmation)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.onAccent)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(AppTheme.burgundyDeep))
                        .padding(.bottom, 24)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - Media Hero
    private func mediaHero(_ item: Listing) -> some View {
        ZStack(alignment: .bottomLeading) {
            ListingMediaView(media: item.media, aspectRatio: 4.0 / 4.7, cornerRadius: 24)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(AppTheme.burgundy.opacity(0.22), lineWidth: 1.2)
                )

            HStack(spacing: 8) {
                Label(
                    item.isStreet ? l10n.modeStreetShort : l10n.modeHomeShort,
                    systemImage: item.isStreet ? "road.lanes" : "house.fill"
                )
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(item.isStreet ? AppTheme.onOchre : AppTheme.onAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(item.isStreet ? AppTheme.ochreBright : AppTheme.burgundy))

                if item.updateCount > 0 {
                    Label(
                        "\(l10n.updatedRecently) · \(l10n.relativeTime(since: item.lastUpdatedAt))",
                        systemImage: "camera.badge.clock"
                    )
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(AppTheme.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.black.opacity(0.78)))
                }

                if item.isReserved {
                    Label(l10n.reservedBadge, systemImage: "lock.fill")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(AppTheme.burgundy))
                }
            }
            .padding(14)
        }
    }

    // MARK: - Location Card
    private func locationCard(_ item: Listing) -> some View {
        let meters = locationManager.distanceMeters(to: item)
        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(AppTheme.ochre.opacity(0.22))
                    .frame(width: 46, height: 46)
                Image(systemName: item.isStreet ? "mappin.and.ellipse" : "lock.shield.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(AppTheme.ochre)
            }

            VStack(alignment: .leading, spacing: 3) {
                if item.isStreet {
                    Text(item.address.streetAndNumber)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.ink)
                    Text(item.address.postalAndCity)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(AppTheme.inkSecondary)
                } else {
                    Text(item.address.postalAndCity)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.ink)
                    Text(l10n.exactAddressInChat)
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .foregroundStyle(AppTheme.brandText)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(l10n.formattedDistance(meters, approximate: item.isHome))
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(AppTheme.brandText)
                Text(l10n.formattedDateTime(item.lastUpdatedAt))
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(AppTheme.inkSecondary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppTheme.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AppTheme.borderStroke, lineWidth: 1)
                )
        )
    }

    // MARK: - Mode-Specific Primary Actions
    @ViewBuilder
    private func primaryActionsSection(_ item: Listing) -> some View {
        if item.isStreet {
            HStack(spacing: 12) {
                Button {
                    locationManager.requestAlwaysIfNeededForGeofence()
                    locationManager.startTrackingStreetPickup(for: item)
                    showFinder = true
                } label: {
                    Label(l10n.findWithRadar, systemImage: "location.north.circle.fill")
                }
                .buttonStyle(BurgundyPrimaryButtonStyle())

                Button {
                    locationManager.openInAppleMaps(listing: item)
                } label: {
                    Label(l10n.openMaps, systemImage: "map.fill")
                }
                .buttonStyle(OchreSecondaryButtonStyle())
            }
        } else if item.ownerAnonymousID != store.currentUserID {
            Button {
                let thread = store.openOrCreateThread(for: item)
                activeChatThread = thread
            } label: {
                Label(
                    item.isReserved ? l10n.reservedCannotMessage : l10n.messageOwner,
                    systemImage: item.isReserved ? "lock.fill" : "bubble.left.and.bubble.right.fill"
                )
            }
            .buttonStyle(BurgundyPrimaryButtonStyle(isDisabled: item.isReserved))
            .disabled(item.isReserved)
        }
    }

    // MARK: - Street Mode: Location-Verified Pickup (<= 100 m) + Kalanları Çek
    private func streetProximityPickupCard(_ item: Listing) -> some View {
        let meters = Int(locationManager.distanceMeters(to: item))
        let unlocked = locationManager.canMarkPickedUp(listing: item, currentUserID: store.currentUserID)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: unlocked ? "checkmark.seal.fill" : "location.circle.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(unlocked ? AppTheme.arrivedGreen : AppTheme.burgundy)

                Text(unlocked ? l10n.proximityUnlockedHint : l10n.proximityLockedHint(meters))
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(AppTheme.ink)
            }

            HStack(spacing: 10) {
                Button {
                    store.markPickedUp(listingID: item.id)
                    dismiss()
                } label: {
                    Label(l10n.markAllPickedUp, systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(BurgundyPrimaryButtonStyle(isDisabled: !unlocked))
                .disabled(!unlocked)

                Button {
                    showUpdateRemainingCamera = true
                } label: {
                    Label(l10n.photoRemaining, systemImage: "camera.fill")
                }
                .buttonStyle(OchreSecondaryButtonStyle())
                .opacity(unlocked ? 1.0 : 0.45)
                .disabled(!unlocked)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(unlocked ? AppTheme.arrivedGreen.opacity(0.14) : AppTheme.secondarySurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(unlocked ? AppTheme.arrivedGreen.opacity(0.5) : AppTheme.borderStroke, lineWidth: 1.2)
                )
        )
    }

    // MARK: - Home Mode Owner Controls (Reserve / Mark Given)
    private func homeOwnerControlsCard(_ item: Listing) -> some View {
        VStack(spacing: 10) {
            Button {
                store.toggleReserve(listingID: item.id)
            } label: {
                Label(
                    item.isReserved ? l10n.cancelReserve : l10n.reserveListing,
                    systemImage: item.isReserved ? "lock.open.fill" : "lock.fill"
                )
            }
            .buttonStyle(OchreSecondaryButtonStyle())

            Button {
                store.markPickedUp(listingID: item.id)
                dismiss()
            } label: {
                Label(l10n.markGivenRemove, systemImage: "checkmark.circle.fill")
            }
            .buttonStyle(BurgundyPrimaryButtonStyle())
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AppTheme.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AppTheme.borderStroke, lineWidth: 1)
                )
        )
    }

    // MARK: - App Store Guideline 1.2 Menu (Melden / Blockieren)
    private func moderationMenu(for item: Listing) -> some View {
        Menu {
            Button(role: .destructive) {
                store.reportListing(item.id)
                withAnimation { showReportToast = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                    withAnimation { showReportToast = false }
                }
            } label: {
                Label(l10n.reportAction, systemImage: "flag.fill")
            }

            if item.ownerAnonymousID != store.currentUserID {
                Button(role: .destructive) {
                    store.blockUser(item.ownerAnonymousID)
                    dismiss()
                } label: {
                    Label(l10n.blockUserAction, systemImage: "hand.raised.fill")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(AppTheme.brandText)
        }
    }
}
