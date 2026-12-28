import SwiftUI

/// Renders a photo (bundled asset or compressed user-captured JPEG).
/// Uses `Color.clear.overlay(...).clipped()` so tall iPhone camera photos never overflow
/// their layout frame or bleed under navigation bars.
struct ListingMediaView: View {
    let media: ListingMedia
    var aspectRatio: CGFloat? = 4.0 / 5.0
    var cornerRadius: CGFloat = 0

    var body: some View {
        Group {
            if let aspectRatio {
                Color.clear
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .overlay { mediaContent }
            } else {
                Color.clear
                    .overlay { mediaContent }
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private var mediaContent: some View {
        if let uiImage = media.uiImage {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
        } else {
            placeholderView
        }
    }

    private var placeholderView: some View {
        ZStack {
            AppTheme.brandHeaderGradient
            TargetRadarRingsView(ringColor: AppTheme.burgundy.opacity(0.28), ringCount: 3, lineWidth: 3)
                .padding(32)
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(AppTheme.onOchre)
        }
    }
}
