import SwiftUI

enum MainTab {
    case discover
    case chats
}

/// Ultra-minimal 3-item bottom navigation bar in Dirty Ochre & Deep Burgundy:
/// [Discover]  ---  ( + )  ---  [Chats]
struct RootTabView: View {
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var notificationManager: NotificationManager
    @EnvironmentObject private var l10n: L10n

    @State private var selectedTab: MainTab = .discover
    @State private var isTabBarHidden = false
    @State private var showPostSheet = false
    @State private var notificationUpdateListingID: UUID?

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .discover:
                    DiscoverView(isTabBarHidden: $isTabBarHidden)
                case .chats:
                    ChatListView(isTabBarHidden: $isTabBarHidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !isTabBarHidden {
                customBottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let errorMsg = store.errorBannerMessage {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: "icloud.slash.fill")
                            .font(.system(size: 16, weight: .bold))
                        Text(errorMsg)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(AppTheme.onAccent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(AppTheme.burgundyDeep)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(AppTheme.ochre, lineWidth: 1.2)
                            )
                    )
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                    .padding(.horizontal, 16)
                    .padding(.top, 56)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if let toastMsg = store.infoToastMessage {
                VStack {
                    Spacer()
                    Text(toastMsg)
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.onOchre)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(AppTheme.ochreBright))
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                        .padding(.bottom, isTabBarHidden ? 24 : 96)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isTabBarHidden)
        .animation(.easeInOut(duration: 0.25), value: store.errorBannerMessage)
        .animation(.easeInOut(duration: 0.25), value: store.infoToastMessage)
        .sheet(isPresented: $showPostSheet) {
            CameraPostFlowView()
        }
        .sheet(item: Binding(
            get: { notificationUpdateListingID.map { IdentifiableUUID(id: $0) } },
            set: { notificationUpdateListingID = $0?.id }
        )) { wrapper in
            CameraPostFlowView(updatingListingID: wrapper.id)
        }
        .onChange(of: notificationManager.pendingUpdatePhotoListingID) { _, newID in
            guard let newID else { return }
            notificationUpdateListingID = newID
            notificationManager.pendingUpdatePhotoListingID = nil
        }
    }

    private var customBottomBar: some View {
        HStack(spacing: 0) {
            // 1. Discover
            tabButton(
                icon: "safari.fill",
                title: l10n.tabDiscover,
                isSelected: selectedTab == .discover
            ) {
                selectedTab = .discover
            }

            // 2. Center elevated (+) Post Button (dartboard ring accent)
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                showPostSheet = true
            } label: {
                ZStack {
                    Circle()
                        .fill(AppTheme.ochreBright)
                        .frame(width: 66, height: 66)
                        .overlay(
                            Circle()
                                .stroke(AppTheme.burgundy, lineWidth: 3)
                        )
                        .shadow(color: AppTheme.burgundyDeep.opacity(0.28), radius: 8, y: 4)

                    Circle()
                        .fill(AppTheme.burgundy)
                        .frame(width: 52, height: 52)

                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(AppTheme.ochreBright)
                }
            }
            .offset(y: -14)
            .frame(maxWidth: .infinity)

            // 3. Anonymous Chats & My Posts
            tabButton(
                icon: "bubble.left.and.bubble.right.fill",
                title: l10n.tabChats,
                isSelected: selectedTab == .chats,
                badgeCount: store.visibleThreads.count
            ) {
                selectedTab = .chats
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(AppTheme.tabBarSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(AppTheme.borderStroke, lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.28), radius: 14, y: 4)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func tabButton(
        icon: String,
        title: String,
        isSelected: Bool,
        badgeCount: Int = 0,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(isSelected ? AppTheme.brandText : AppTheme.inkSecondary)

                    if badgeCount > 0 {
                        Text("\(badgeCount)")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppTheme.onAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(AppTheme.burgundy))
                            .offset(x: 10, y: -5)
                    }
                }

                Text(title)
                    .font(.system(.caption2, design: .rounded, weight: isSelected ? .heavy : .semibold))
                    .foregroundStyle(isSelected ? AppTheme.brandText : AppTheme.inkSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

private struct IdentifiableUUID: Identifiable {
    let id: UUID
}
