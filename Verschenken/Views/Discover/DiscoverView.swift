import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var l10n: L10n

    @Binding var isTabBarHidden: Bool

    @State private var showMap = false
    @State private var selectedListing: Listing?
    @State private var finderListing: Listing?
    @State private var activeChatThread: ChatThread?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.backgroundGradient.ignoresSafeArea()

                VStack(spacing: 0) {
                    headerBar
                    radiusAndFilterBar

                    if showMap {
                        DiscoverMapView(
                            listings: visibleListings,
                            onOpenDetail: { selectedListing = $0 },
                            onOpenFinder: { finderListing = $0 },
                            onOpenChat: { openChat(for: $0) }
                        )
                    } else {
                        infiniteFeedView
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedListing) { listing in
                ListingDetailView(listingID: listing.id)
            }
            .navigationDestination(item: $activeChatThread) { thread in
                ChatDetailView(threadID: thread.id)
            }
            .fullScreenCover(item: $finderListing) { listing in
                AirTagFinderView(listingID: listing.id)
            }
            .onChange(of: selectedListing) { _, newVal in
                isTabBarHidden = (newVal != nil || activeChatThread != nil)
            }
            .onChange(of: activeChatThread) { _, newVal in
                isTabBarHidden = (newVal != nil || selectedListing != nil)
            }
        }
    }

    private var visibleListings: [Listing] {
        store.visibleListings(locationManager: locationManager)
    }

    // MARK: - Top Brand Header
    private var headerBar: some View {
        HStack(spacing: 10) {
            // Mini black + 2 burgundy rings + ochre box emblem echoing the App Icon
            ZStack {
                Circle()
                    .fill(Color.black)
                    .frame(width: 38, height: 38)
                Circle()
                    .stroke(AppTheme.burgundy, lineWidth: 2.2)
                    .frame(width: 35, height: 35)
                Circle()
                    .stroke(AppTheme.burgundyLight.opacity(0.9), lineWidth: 1.8)
                    .frame(width: 26, height: 26)
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AppTheme.ochreBright)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(l10n.appName)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(AppTheme.brandText)
                Text("\(Int(store.selectedRadiusKm)) km · \(visibleListings.count)")
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(AppTheme.inkSecondary)
            }

            Spacer()

            // Feed <-> Map toggle
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                    showMap.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: showMap ? "rectangle.stack.fill" : "map.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text(showMap ? l10n.feedMode : l10n.mapMode)
                        .font(.system(.caption, design: .rounded, weight: .bold))
                }
                .foregroundStyle(AppTheme.onAccent)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Capsule().fill(AppTheme.burgundy))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(AppTheme.headerSurface)
    }

    // MARK: - km Radius & Mode Filter Bar
    private var radiusAndFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // km Radius chips
                ForEach(VerschenkenStore.radiusOptionsKm, id: \.self) { km in
                    let selected = store.selectedRadiusKm == km
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.selectedRadiusKm = km
                        }
                        Task { await store.refreshNearbyListings() }
                    } label: {
                        HStack(spacing: 4) {
                            if selected {
                                Image(systemName: "scope")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            Text("\(Int(km)) km")
                                .font(.system(.caption, design: .rounded, weight: .bold))
                        }
                        .foregroundStyle(selected ? AppTheme.onAccent : AppTheme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(selected ? AppTheme.burgundy : AppTheme.secondarySurface)
                        )
                        .overlay(
                            Capsule()
                                .stroke(AppTheme.borderStroke.opacity(selected ? 0 : 1), lineWidth: 1)
                        )
                    }
                }

                Divider()
                    .frame(height: 18)
                    .padding(.horizontal, 2)

                // Street / Home quick filter
                ForEach(FeedModeFilter.allCases) { filter in
                    let selected = store.modeFilter == filter
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.modeFilter = filter
                        }
                    } label: {
                        Text(filterTitle(filter))
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(selected ? AppTheme.onOchre : AppTheme.inkSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(selected ? AppTheme.ochre : AppTheme.cardSurface)
                            )
                            .overlay(
                                Capsule()
                                    .stroke(selected ? AppTheme.ochreBright : AppTheme.borderStroke, lineWidth: 1)
                            )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(AppTheme.headerSurface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppTheme.borderStroke)
                .frame(height: 1)
        }
    }

    private func filterTitle(_ filter: FeedModeFilter) -> String {
        switch filter {
        case .all: return l10n.allFilter
        case .street: return l10n.modeStreetShort
        case .home: return l10n.modeHomeShort
        }
    }

    // MARK: - Infinite Scroll Feed (CloudKit Live + Pull-to-Refresh)
    private var infiniteFeedView: some View {
        Group {
            if store.isLoadingFeed && visibleListings.isEmpty {
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(AppTheme.ochre)
                    Text(l10n.syncingLabel)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(AppTheme.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if visibleListings.isEmpty {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 16) {
                        ZStack {
                            TargetRadarRingsView(ringColor: AppTheme.burgundy.opacity(0.28), ringCount: 3, lineWidth: 2.5)
                                .frame(width: 120, height: 120)
                            Image(systemName: "shippingbox")
                                .font(.system(size: 38, weight: .semibold))
                                .foregroundStyle(AppTheme.ochre)
                        }
                        Text(l10n.noListingsInRadius)
                            .font(.system(.subheadline, design: .rounded, weight: .medium))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(AppTheme.inkSecondary)
                            .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
                }
                .refreshable {
                    await store.refreshNearbyListings()
                }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 18) {
                        ForEach(visibleListings) { item in
                            DiscoverListingCard(
                                listing: item,
                                isOwnListing: item.ownerAnonymousID == store.currentUserID,
                                distanceMeters: locationManager.distanceMeters(to: item),
                                onTapCard: { selectedListing = item },
                                onTapFinder: { finderListing = item },
                                onTapChat: { openChat(for: item) }
                            )
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 100)
                }
                .refreshable {
                    await store.refreshNearbyListings()
                }
            }
        }
    }

    private func openChat(for listing: Listing) {
        let thread = store.openOrCreateThread(for: listing)
        activeChatThread = thread
    }
}

// MARK: - Feed Card (Photo/Video on Top + Clean Location Info Directly Below)
private struct DiscoverListingCard: View {
    @EnvironmentObject private var l10n: L10n

    let listing: Listing
    let isOwnListing: Bool
    let distanceMeters: Double
    let onTapCard: () -> Void
    let onTapFinder: () -> Void
    let onTapChat: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Photo or short video
            ZStack(alignment: .topLeading) {
                ListingMediaView(media: listing.media, aspectRatio: 4.0 / 4.6)

                // Top badges: Street vs Home + Updated / Video indicator
                HStack(spacing: 6) {
                    HStack(spacing: 5) {
                        Image(systemName: listing.isStreet ? "road.lanes" : "house.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(listing.isStreet ? l10n.modeStreetShort : l10n.modeHomeShort)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                    }
                    .foregroundStyle(listing.isStreet ? AppTheme.onOchre : AppTheme.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(listing.isStreet ? AppTheme.ochreBright.opacity(0.95) : AppTheme.burgundy.opacity(0.94))
                    )

                    if listing.updateCount > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "camera.badge.clock")
                                .font(.system(size: 10, weight: .bold))
                            Text(l10n.updatedRecently)
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                        }
                        .foregroundStyle(AppTheme.onAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(.black.opacity(0.75)))
                    }

                    Spacer()

                    // Distance + relative time pill
                    HStack(spacing: 4) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(l10n.formattedDistance(distanceMeters, approximate: listing.isHome))
                            .font(.system(.caption, design: .rounded, weight: .heavy))
                    }
                    .foregroundStyle(AppTheme.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.black.opacity(0.78)))
                }
                .padding(12)

                if listing.isReserved {
                    VStack {
                        Spacer()
                        HStack {
                            Label(l10n.reservedBadge, systemImage: "lock.fill")
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(AppTheme.onAccent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(AppTheme.burgundy))
                            Spacer()
                        }
                        .padding(12)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTapCard)

            // Location bar directly underneath photo/video (Street + Nr + PLZ + City)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: listing.isStreet ? "mappin.and.ellipse" : "lock.shield.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(AppTheme.ochre)

                        if listing.isStreet {
                            Text(listing.address.streetAndNumber)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(AppTheme.ink)
                                .lineLimit(1)
                        } else {
                            Text(listing.address.postalAndCity)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(AppTheme.ink)
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 6) {
                        if listing.isStreet {
                            Text(listing.address.postalAndCity)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .foregroundStyle(AppTheme.inkSecondary)
                                .lineLimit(1)
                        } else {
                            Text(l10n.exactAddressInChat)
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .foregroundStyle(AppTheme.brandText)
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.system(size: 10, weight: .semibold))
                        Text(l10n.formattedDateTime(listing.lastUpdatedAt))
                            .font(.system(.caption2, design: .rounded, weight: .semibold))
                    }
                    .foregroundStyle(AppTheme.inkSecondary)
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onTapCard)

                Spacer()

                // Quick mode-specific action button
                if listing.isStreet {
                    Button(action: onTapFinder) {
                        HStack(spacing: 5) {
                            Image(systemName: "location.north.circle.fill")
                                .font(.system(size: 16, weight: .bold))
                            Text(l10n.t("Finden", tr: "Bul", en: "Find"))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                        }
                        .foregroundStyle(AppTheme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(AppTheme.burgundy))
                    }
                } else if isOwnListing {
                    Button(action: onTapCard) {
                        HStack(spacing: 5) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 14, weight: .bold))
                            Text(l10n.manageOwnListing)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                        }
                        .foregroundStyle(AppTheme.onOchre)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(AppTheme.ochre))
                    }
                } else {
                    Button(action: onTapChat) {
                        HStack(spacing: 5) {
                            Image(systemName: "bubble.left.fill")
                                .font(.system(size: 14, weight: .bold))
                            Text(l10n.t("Chat", tr: "Mesaj", en: "Chat"))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                        }
                        .foregroundStyle(AppTheme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(listing.isReserved ? AppTheme.inkSecondary : AppTheme.burgundy))
                    }
                    .disabled(listing.isReserved)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(AppTheme.cardSurface)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppTheme.borderStroke, lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.22), radius: 10, x: 0, y: 5)
    }
}
