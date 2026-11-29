import SwiftUI
import UIKit

// MARK: - Color tokens

/// Semantic color tokens. Every token resolves separately for light and dark appearance,
/// and the light/dark foreground tokens keep at least 4.5:1 contrast on `surface`.
enum DPColor {
    // Brand
    static let primary = dynamic(light: 0x1B5AD6, dark: 0x7AA5FF)
    static let primaryStrong = dynamic(light: 0x1546AD, dark: 0x9DBDFF)
    static let primarySoft = dynamic(light: 0xE7EEFC, dark: 0x18253F)
    static let onPrimary = dynamic(light: 0xFFFFFF, dark: 0x0A1530)

    // Canvas
    static let background = dynamic(light: 0xF4F6F9, dark: 0x0A0C10)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x14171D)
    static let surfaceRaised = dynamic(light: 0xFFFFFF, dark: 0x1B1F27)
    static let surfaceMuted = dynamic(light: 0xECEFF4, dark: 0x1F232C)
    static let separator = dynamic(light: 0xDCE1E8, dark: 0x2A2F3A)

    // Text
    static let textPrimary = Color(uiColor: .label)
    static let textSecondary = Color(uiColor: .secondaryLabel)
    static let textTertiary = Color(uiColor: .tertiaryLabel)

    // Status. Warning and critical are reserved for states that need attention.
    static let success = dynamic(light: 0x0B7A55, dark: 0x45D39C)
    static let successSoft = dynamic(light: 0xE3F4EC, dark: 0x12291F)
    static let warning = dynamic(light: 0x9A5600, dark: 0xFFB54D)
    static let warningSoft = dynamic(light: 0xFCF1E1, dark: 0x2E2210)
    static let critical = dynamic(light: 0xC02A1E, dark: 0xFF7A6E)
    static let criticalSoft = dynamic(light: 0xFBE8E6, dark: 0x331816)
    static let snoozed = dynamic(light: 0x5B45C9, dark: 0xB2A4FF)
    static let snoozedSoft = dynamic(light: 0xEEEAFB, dark: 0x221D3B)
    static let neutral = dynamic(light: 0x5D6675, dark: 0xA2AAB8)
    static let neutralSoft = dynamic(light: 0xEDEFF3, dark: 0x22262E)

    /// Categorical palette for charts: distinguishable in both appearances and never
    /// reusing the warning or critical hues, so a data series never reads as an alert.
    static let chartSeries: [Color] = [
        dynamic(light: 0x1B5AD6, dark: 0x7AA5FF),
        dynamic(light: 0x0E8C99, dark: 0x4FD1DB),
        dynamic(light: 0x7048D6, dark: 0xB59CFF),
        dynamic(light: 0xB8336A, dark: 0xF07FAE),
        dynamic(light: 0x5E7F12, dark: 0xA9D453),
        dynamic(light: 0x4D5B70, dark: 0xA5B2C6)
    ]

    static func chartColor(at index: Int) -> Color {
        chartSeries[((index % chartSeries.count) + chartSeries.count) % chartSeries.count]
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

// MARK: - Typography

/// Text styles built on Dynamic Type text styles so every token scales with the user's
/// preferred size. Numbers use rounded, monospaced digits so doses and times align.
enum DPFont {
    static let screenTitle = Font.largeTitle.weight(.bold)
    static let sectionTitle = Font.title3.weight(.semibold)
    static let cardTitle = Font.headline
    static let body = Font.body
    static let bodyEmphasis = Font.body.weight(.semibold)
    static let caption = Font.footnote
    static let captionEmphasis = Font.footnote.weight(.semibold)
    static let micro = Font.caption2.weight(.medium)

    static let doseValueLarge = Font.system(.largeTitle, design: .rounded).weight(.semibold).monospacedDigit()
    static let doseValue = Font.system(.title2, design: .rounded).weight(.semibold).monospacedDigit()
    static let doseValueCompact = Font.system(.headline, design: .rounded).weight(.semibold).monospacedDigit()
    static let time = Font.system(.subheadline, design: .rounded).weight(.semibold).monospacedDigit()
    static let metricValue = Font.system(.title, design: .rounded).weight(.bold).monospacedDigit()
}

// MARK: - Layout

enum DPSpacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 28
    static let xxxl: CGFloat = 40

    /// Horizontal screen margin. Kept modest so content fits on smaller iPhones.
    static let screen: CGFloat = 16
}

enum DPRadius {
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 22
}

enum DPElevation {
    case flat
    case card
    case raised

    var shadowOpacity: Double {
        switch self {
        case .flat: 0
        case .card: 0.04
        case .raised: 0.08
        }
    }

    var shadowRadius: CGFloat {
        switch self {
        case .flat: 0
        case .card: 8
        case .raised: 16
        }
    }

    var shadowY: CGFloat {
        switch self {
        case .flat: 0
        case .card: 2
        case .raised: 6
        }
    }
}

// MARK: - Motion

enum DPMotion {
    /// The single standard transition curve. Callers go through `dpAnimation` so Reduce
    /// Motion replaces movement with an instant change.
    static let standard = Animation.snappy(duration: 0.28)
}

private struct DPAnimationModifier<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : DPMotion.standard, value: value)
    }
}

extension View {
    func dpAnimation<Value: Equatable>(value: Value) -> some View {
        modifier(DPAnimationModifier(value: value))
    }
}

/// Runs `body` inside the standard animation unless Reduce Motion is on.
@MainActor
func withDPAnimation(reduceMotion: Bool, _ body: () -> Void) {
    if reduceMotion {
        body()
    } else {
        withAnimation(DPMotion.standard, body)
    }
}
