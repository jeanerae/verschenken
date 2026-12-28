import SwiftUI

/// 100% anonymous 1-to-1 chat used exclusively for indoor ("Evde") items.
/// Supports one-tap starter prompts, owner Reserve/Unreserve, one-tap Address Share,
/// and Mark Given (which deletes the listing and purges the conversation).
struct ChatDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var l10n: L10n

    let threadID: UUID

    @State private var draftMessage = ""
    @State private var showReportToast = false

    private var thread: ChatThread? {
        store.threads.first(where: { $0.id == threadID })
    }

    private var listing: Listing? {
        guard let thread else { return nil }
        return store.listing(for: thread.listingID)
    }

    var body: some View {
        ZStack {
            AppTheme.backgroundGradient.ignoresSafeArea()

            if let thread, let item = listing, item.status != .pickedUp {
                let isOwner = thread.ownerAnonymousID == store.currentUserID

                VStack(spacing: 0) {
                    itemBanner(item: item, thread: thread, isOwner: isOwner)

                    ScrollViewReader { proxy in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 10) {
                                // Anonymity privacy notice
                                Text(l10n.anonymousNotice)
                                    .font(.system(.caption2, design: .rounded, weight: .medium))
                                    .foregroundStyle(AppTheme.inkSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AppTheme.secondarySurface))
                                    .padding(.top, 8)

                                ForEach(thread.messages) { msg in
                                    messageBubble(msg, isMine: msg.senderAnonymousID == store.currentUserID)
                                        .id(msg.id)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 16)
                        }
                        .onChange(of: thread.messages.count) { _, _ in
                            if let lastID = thread.messages.last?.id {
                                withAnimation {
                                    proxy.scrollTo(lastID, anchor: .bottom)
                                }
                            }
                        }
                    }

                    // Quick starter chips for buyers when starting a conversation
                    if !isOwner && thread.messages.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach([l10n.quickMsg1, l10n.quickMsg2, l10n.quickMsg3], id: \.self) { prompt in
                                    Button {
                                        store.sendMessage(in: thread.id, text: prompt)
                                    } label: {
                                        Text(prompt)
                                            .font(.system(.caption, design: .rounded, weight: .bold))
                                            .foregroundStyle(AppTheme.onOchre)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(Capsule().fill(AppTheme.ochre))
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                        }
                    }

                    inputBar(threadID: thread.id)
                }
                .task(id: thread.id) {
                    // Live poll CloudKit messages while this chat is open (every 4 seconds)
                    while !Task.isCancelled {
                        await store.refreshMessages(forThreadID: thread.id)
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                    }
                }
                .navigationTitle(isOwner ? l10n.anonymousSeeker(thread.seekerBadgeNumber) : l10n.anonymousOwner)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button(role: .destructive) {
                                store.reportListing(item.id)
                                withAnimation { showReportToast = true }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                    withAnimation { showReportToast = false }
                                }
                            } label: {
                                Label(l10n.reportAction, systemImage: "flag.fill")
                            }

                            Button(role: .destructive) {
                                store.blockUser(thread.otherParticipantID(for: store.currentUserID))
                                dismiss()
                            } label: {
                                Label(l10n.blockUserAction, systemImage: "hand.raised.fill")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle.fill")
                                .foregroundStyle(AppTheme.brandText)
                        }
                    }
                }
            } else {
                ProgressView()
                    .onAppear { dismiss() }
            }

            if showReportToast {
                VStack {
                    Spacer()
                    Text(l10n.reportedConfirmation)
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.onAccent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(AppTheme.burgundyDeep))
                        .padding(.bottom, 74)
                }
            }
        }
    }

    private func itemBanner(item: Listing, thread: ChatThread, isOwner: Bool) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ListingMediaView(media: item.media, aspectRatio: 1, cornerRadius: 10)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.address.postalAndCity)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.ink)
                    Text(item.isReserved ? l10n.reservedBadge : l10n.modeHome)
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(item.isReserved ? AppTheme.brandText : AppTheme.inkSecondary)
                }
                Spacer()
            }

            if isOwner {
                HStack(spacing: 8) {
                    Button {
                        store.toggleReserve(listingID: item.id, forUserID: thread.seekerAnonymousID)
                    } label: {
                        Label(
                            item.isReserved ? l10n.cancelReserve : l10n.reserveListing,
                            systemImage: item.isReserved ? "lock.open.fill" : "lock.fill"
                        )
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(AppTheme.onOchre)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(AppTheme.ochre))
                    }

                    Button {
                        store.shareOwnerAddress(in: thread.id)
                    } label: {
                        Label(l10n.shareAddressInChat, systemImage: "mappin.and.ellipse")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(AppTheme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(AppTheme.secondarySurface))
                    }

                    Spacer()

                    Button {
                        store.markPickedUp(listingID: item.id)
                        dismiss()
                    } label: {
                        Label(l10n.t("Abgegeben", tr: "Verildi", en: "Given"), systemImage: "checkmark.circle.fill")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(AppTheme.onAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(AppTheme.burgundy))
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(AppTheme.cardSurface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(AppTheme.borderStroke).frame(height: 1)
        }
    }

    private func messageBubble(_ msg: ChatMessage, isMine: Bool) -> some View {
        HStack {
            if isMine { Spacer(minLength: 48) }

            VStack(alignment: isMine ? .trailing : .leading, spacing: 3) {
                Text(msg.text)
                    .font(.system(.subheadline, design: .rounded, weight: msg.isAddressShare ? .bold : .regular))
                    .foregroundStyle(isMine ? AppTheme.onAccent : AppTheme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(isMine ? AppTheme.burgundy : AppTheme.cardSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(msg.isAddressShare ? AppTheme.ochre : AppTheme.borderStroke, lineWidth: msg.isAddressShare ? 1.5 : 0.8)
                            )
                    )
            }

            if !isMine { Spacer(minLength: 48) }
        }
    }

    private func inputBar(threadID: UUID) -> some View {
        HStack(spacing: 10) {
            TextField(l10n.messagePlaceholder, text: $draftMessage, axis: .vertical)
                .lineLimit(1...4)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(AppTheme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(AppTheme.cardSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(AppTheme.borderStroke, lineWidth: 1)
                        )
                )

            Button {
                let text = draftMessage
                draftMessage = ""
                store.sendMessage(in: threadID, text: text)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(draftMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                     ? AppTheme.inkSecondary.opacity(0.4)
                                     : AppTheme.burgundy)
            }
            .disabled(draftMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(AppTheme.headerSurface)
    }
}
