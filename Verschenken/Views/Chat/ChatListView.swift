import SwiftUI

struct ChatListView: View {
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var l10n: L10n

    @Binding var isTabBarHidden: Bool

    @State private var segment: Int = 0
    @State private var selectedThread: ChatThread?
    @State private var selectedListing: Listing?
    @State private var showPrivacyInfo = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.backgroundGradient.ignoresSafeArea()

                VStack(spacing: 12) {
                    // Header + Segment
                    VStack(spacing: 12) {
                        HStack {
                            Text(l10n.tabChats)
                                .font(.system(.title2, design: .rounded, weight: .heavy))
                                .foregroundStyle(AppTheme.brandText)
                            Spacer()
                            Label(l10n.t("Anonym", tr: "Anonim", en: "Anonymous"), systemImage: "theatermasks.fill")
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(AppTheme.onOchre)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(AppTheme.ochre))

                            Button {
                                showPrivacyInfo = true
                            } label: {
                                Image(systemName: "info.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(AppTheme.brandText)
                            }
                        }

                        Picker("", selection: $segment) {
                            Text(l10n.myChatsSegment).tag(0)
                            Text("\(l10n.myPostsSegment) (\(store.myActiveListings.count))").tag(1)
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                    if segment == 0 {
                        threadsList
                    } else {
                        myPostsList
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedThread) { thread in
                ChatDetailView(threadID: thread.id)
            }
            .navigationDestination(item: $selectedListing) { item in
                ListingDetailView(listingID: item.id)
            }
            .onChange(of: selectedThread) { _, newVal in
                isTabBarHidden = (newVal != nil || selectedListing != nil)
            }
            .onChange(of: selectedListing) { _, newVal in
                isTabBarHidden = (newVal != nil || selectedThread != nil)
            }
            .sheet(isPresented: $showPrivacyInfo) {
                PrivacyInfoSheet()
            }
            .task {
                await store.refreshChatsAndMyPosts()
            }
        }
    }

    private var threadsList: some View {
        Group {
            if store.visibleThreads.isEmpty {
                emptyState(icon: "bubble.left.and.bubble.right.fill", text: l10n.noChatsYet)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        ForEach(store.visibleThreads) { thread in
                            if let item = store.listing(for: thread.listingID) {
                                Button {
                                    selectedThread = thread
                                } label: {
                                    HStack(spacing: 12) {
                                        ListingMediaView(media: item.media, aspectRatio: 1, cornerRadius: 14)
                                            .frame(width: 62, height: 62)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(thread.ownerAnonymousID == store.currentUserID
                                                     ? l10n.anonymousSeeker(thread.seekerBadgeNumber)
                                                     : l10n.anonymousOwner)
                                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                                    .foregroundStyle(AppTheme.ink)
                                                Spacer()
                                                Text(l10n.relativeTime(since: thread.updatedAt))
                                                    .font(.system(.caption2, design: .rounded))
                                                    .foregroundStyle(AppTheme.inkSecondary)
                                            }

                                            Text(thread.lastMessageText.isEmpty ? item.address.postalAndCity : thread.lastMessageText)
                                                .font(.system(.caption, design: .rounded))
                                                .foregroundStyle(AppTheme.inkSecondary)
                                                .lineLimit(1)

                                            if item.isReserved {
                                                Label(l10n.reservedBadge, systemImage: "lock.fill")
                                                    .font(.system(.caption2, design: .rounded, weight: .bold))
                                                    .foregroundStyle(AppTheme.brandText)
                                            }
                                        }
                                    }
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .fill(AppTheme.cardSurface)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                    .stroke(AppTheme.borderStroke, lineWidth: 1)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
                .refreshable {
                    await store.refreshChatsAndMyPosts()
                }
            }
        }
    }

    private var myPostsList: some View {
        Group {
            if store.myActiveListings.isEmpty {
                emptyState(icon: "shippingbox.fill", text: l10n.noMyPostsYet)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        ForEach(store.myActiveListings) { item in
                            Button {
                                selectedListing = item
                            } label: {
                                HStack(spacing: 12) {
                                    ListingMediaView(media: item.media, aspectRatio: 1, cornerRadius: 14)
                                        .frame(width: 64, height: 64)

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(item.isStreet ? l10n.modeStreetShort : l10n.modeHomeShort)
                                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                                .foregroundStyle(item.isStreet ? AppTheme.onOchre : AppTheme.onAccent)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Capsule().fill(item.isStreet ? AppTheme.ochreBright : AppTheme.burgundy))

                                            if item.isReserved {
                                                Text(l10n.reservedBadge)
                                                    .font(.system(.caption2, design: .rounded, weight: .bold))
                                                    .foregroundStyle(AppTheme.brandText)
                                            }
                                        }

                                        Text(item.address.fullStreetLine)
                                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                                            .foregroundStyle(AppTheme.ink)
                                            .lineLimit(1)

                                        Text(l10n.formattedDateTime(item.lastUpdatedAt))
                                            .font(.system(.caption2, design: .rounded, weight: .semibold))
                                            .foregroundStyle(AppTheme.inkSecondary)
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(AppTheme.inkSecondary)
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(AppTheme.cardSurface)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .stroke(AppTheme.borderStroke, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
                .refreshable {
                    await store.refreshChatsAndMyPosts()
                }
            }
        }
    }

    private func emptyState(icon: String, text: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundStyle(AppTheme.burgundy.opacity(0.65))
            Text(text)
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .foregroundStyle(AppTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 70)
    }
}

/// Clean DSGVO / App Store Privacy & Moderation Info Sheet
private struct PrivacyInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var l10n: L10n

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.backgroundGradient.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(l10n.t("100 % Anonym & Kostenlos", tr: "%100 Anonim & Ücretsiz", en: "100% Anonymous & Free"), systemImage: "lock.shield.fill")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(AppTheme.brandText)

                        Text(l10n.privacySummary)
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundStyle(AppTheme.ink)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(AppTheme.cardSurface)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AppTheme.borderStroke, lineWidth: 1))
                    )

                    HStack {
                        Text(l10n.blockedUsersCountTitle)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(AppTheme.ink)
                        Spacer()
                        Text("\(store.blockedUserIDs.count)")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(AppTheme.brandText)
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(AppTheme.cardSurface)
                    )

                    VStack(alignment: .leading, spacing: 10) {
                        Label(l10n.communityRulesTitle, systemImage: "checkmark.shield.fill")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(AppTheme.brandText)

                        Text(l10n.communityRulesSummary)
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(AppTheme.inkSecondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(AppTheme.cardSurface)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AppTheme.borderStroke, lineWidth: 1))
                    )

                    if let policyURL = URL(string: "https://jeanerae.github.io/verschenken/privacy-policy.html") {
                        Link(destination: policyURL) {
                            HStack {
                                Label(l10n.privacyPolicyLink, systemImage: "doc.text.fill")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(AppTheme.brandText)
                            .padding(16)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(AppTheme.cardSurface)
                                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AppTheme.borderStroke, lineWidth: 1))
                            )
                        }
                    }

                    if let supportURL = URL(string: "https://jeanerae.github.io/verschenken/support.html") {
                        Link(destination: supportURL) {
                            HStack {
                                Label(l10n.supportLinkLabel, systemImage: "envelope.fill")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(AppTheme.brandText)
                            .padding(16)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(AppTheme.cardSurface)
                                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AppTheme.borderStroke, lineWidth: 1))
                            )
                        }
                    }

                    if !store.blockedUserIDs.isEmpty {
                        Button {
                            store.unblockAllUsers()
                        } label: {
                            Text(l10n.unblockAllAction)
                        }
                        .buttonStyle(OchreSecondaryButtonStyle())
                    }

                    Spacer()
                }
                .padding(18)
            }
            .navigationTitle(l10n.privacyInfoTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.close) { dismiss() }
                        .foregroundStyle(AppTheme.brandText)
                }
            }
        }
    }
}
