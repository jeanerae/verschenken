import SwiftUI
import UIKit

/// Verschenken adaptive visual identity:
/// Follows iOS System Theme (Dark / Light).
/// - Dark Mode (signature look): Obsidian Black + Deep Burgundy Red + Dirty Ochre Yellow
/// - Light Mode: Warm Parchment Ochre + Deep Burgundy Red + Dirty Ochre Yellow
enum AppTheme {
    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> UIColor {
        UIColor(red: r/255.0, green: g/255.0, blue: b/255.0, alpha: a)
    }

    // MARK: - Core Brand Accents
    /// Dirty ochre / mustard yellow
    static let ochre = adaptive(
        light: rgb(206, 160, 48),       // #CEA030
        dark: rgb(216, 172, 58)         // #D8AC3A
    )
    static let ochreDeep = adaptive(
        light: rgb(168, 124, 30),       // #A87C1E
        dark: rgb(176, 132, 36)         // #B08424
    )
    static let ochreBright = adaptive(
        light: rgb(232, 198, 108),      // #E8C66C
        dark: rgb(228, 188, 78)         // #E4BC4E
    )

    /// Deep burgundy / maroon red
    static let burgundy = adaptive(
        light: rgb(122, 22, 37),        // #7A1625
        dark: rgb(156, 30, 48)          // #9C1E30 (richer visibility on black)
    )
    static let burgundyDeep = adaptive(
        light: rgb(82, 14, 25),         // #520E19
        dark: rgb(104, 16, 30)          // #68101E
    )
    static let burgundyLight = adaptive(
        light: rgb(158, 42, 59),
        dark: rgb(186, 48, 68)
    )

    // MARK: - Adaptive Surfaces (Obsidian Black in Dark Mode, Warm Ochre-Cream in Light Mode)
    static let canvasTop = adaptive(
        light: rgb(242, 232, 204),      // warm ochre parchment
        dark: rgb(11, 9, 10)            // #0B090A obsidian black
    )
    static let canvasBottom = adaptive(
        light: rgb(232, 218, 180),      // deeper warm ochre
        dark: rgb(20, 14, 15)           // #140E0F subtle burgundy-tinted black
    )
    static let headerSurface = adaptive(
        light: rgb(242, 232, 204, 0.96),
        dark: rgb(14, 11, 12, 0.96)     // #0E0B0C
    )
    static let cardSurface = adaptive(
        light: rgb(252, 247, 234),      // #FCF7EA
        dark: rgb(26, 20, 21)           // #1A1415 elevated smoked black
    )
    static let secondarySurface = adaptive(
        light: rgb(234, 220, 184),      // #EADCB8
        dark: rgb(36, 28, 29)           // #241C1D
    )
    static let inputSurface = adaptive(
        light: rgb(244, 236, 212),
        dark: rgb(32, 25, 26)
    )
    static let tabBarSurface = adaptive(
        light: rgb(244, 234, 206, 0.97),
        dark: rgb(18, 13, 14, 0.97)
    )
    static let borderStroke = adaptive(
        light: rgb(122, 22, 37, 0.18),
        dark: rgb(216, 172, 58, 0.24)   // subtle dirty-ochre hairline on black
    )

    // MARK: - Typography & Contrast Colors
    static let ink = adaptive(
        light: rgb(32, 20, 16),         // #201410
        dark: rgb(245, 238, 222)        // #F5EEDE warm off-white on black
    )
    static let inkSecondary = adaptive(
        light: rgb(96, 74, 60),
        dark: rgb(176, 160, 138)        // warm sand gray on black
    )
    /// Accent text that stays crisp on both Light (burgundy) and Dark (dirty ochre) surfaces
    static let brandText = adaptive(
        light: rgb(92, 16, 28),
        dark: rgb(232, 194, 86)         // dirty ochre gold on black
    )
    /// Always-light text/icons placed directly on burgundy or dark radar backgrounds
    static let onAccent = Color(red: 253/255, green: 248/255, blue: 236/255)
    /// Always-dark text/icons placed directly on dirty-ochre yellow buttons/badges
    static let onOchre = Color(red: 24/255, green: 12/255, blue: 14/255)

    /// Warm earthy green for "Arrived / Near" state on AirTag Finder
    static let arrivedGreen = adaptive(
        light: rgb(42, 108, 60),
        dark: rgb(58, 152, 84)
    )

    // MARK: - Gradients
    static let backgroundGradient = LinearGradient(
        colors: [canvasTop, canvasBottom],
        startPoint: .top,
        endPoint: .bottom
    )

    static let brandHeaderGradient = LinearGradient(
        colors: [ochreBright, ochre],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// AirTag Finder gradients (always dramatic dark black-red / dark-ochre / deep-green)
    static let finderFarGradient = LinearGradient(
        colors: [Color(red: 18/255, green: 6/255, blue: 9/255), Color(red: 112/255, green: 18/255, blue: 32/255)],
        startPoint: .top,
        endPoint: .bottom
    )

    static let finderNearGradient = LinearGradient(
        colors: [Color(red: 36/255, green: 26/255, blue: 8/255), Color(red: 174/255, green: 132/255, blue: 34/255)],
        startPoint: .top,
        endPoint: .bottom
    )

    static let finderArrivedGradient = LinearGradient(
        colors: [Color(red: 16/255, green: 48/255, blue: 28/255), Color(red: 44/255, green: 116/255, blue: 66/255)],
        startPoint: .top,
        endPoint: .bottom
    )
}

// MARK: - Reusable Dartboard Target Rings (Echoes App Icon)
struct TargetRadarRingsView: View {
    var ringColor: Color = AppTheme.burgundy.opacity(0.32)
    var ringCount: Int = 4
    var lineWidth: CGFloat = 2
    var animated: Bool = false

    @State private var pulse = false

    var body: some View {
        ZStack {
            ForEach(0..<ringCount, id: \.self) { index in
                let fraction = CGFloat(index + 1) / CGFloat(ringCount)
                Circle()
                    .stroke(ringColor.opacity(1.0 - Double(index) * 0.16), lineWidth: lineWidth)
                    .scaleEffect(animated ? (pulse ? fraction * 1.05 : fraction * 0.96) : fraction)
            }
        }
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - Brand Primary Button Style (Burgundy Red)
struct BurgundyPrimaryButtonStyle: ButtonStyle {
    var isDisabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded, weight: .bold))
            .foregroundStyle(AppTheme.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isDisabled ? AppTheme.inkSecondary.opacity(0.35) : (configuration.isPressed ? AppTheme.burgundyDeep : AppTheme.burgundy))
            )
            .scaleEffect(configuration.isPressed && !isDisabled ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Brand Secondary Button Style (Dirty Ochre Yellow)
struct OchreSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(AppTheme.onOchre)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(configuration.isPressed ? AppTheme.ochreDeep : AppTheme.ochre)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(AppTheme.burgundy.opacity(0.4), lineWidth: 1.2)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
