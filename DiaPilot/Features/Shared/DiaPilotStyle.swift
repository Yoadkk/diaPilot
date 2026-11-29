import SwiftUI
import UIKit

/// Legacy style names used throughout the app, now backed by the semantic design tokens
/// in `DPTheme.swift` so every screen shares one palette.
enum DiaPilotStyle {
    static let appPrimary = DPColor.primary
    static let appPrimaryStrong = DPColor.primaryStrong
    static let appPrimarySoft = DPColor.primarySoft
    static let appBackground = DPColor.background
    static let appSurface = DPColor.surface
    static let appSecondarySurface = DPColor.surfaceMuted
    static let appTextPrimary = DPColor.textPrimary
    static let appTextSecondary = DPColor.textSecondary
    /// Supporting accent. Uses the success hue so "complete" states read consistently.
    static let appAccent = DPColor.success
    static let orange = DPColor.warning
    static let border = DPColor.separator
}

struct DiaPilotCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(DPColor.surface, in: .rect(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(DPColor.separator.opacity(colorScheme == .dark ? 1 : 0.7), lineWidth: 1)
            }
            .shadow(
                color: .black.opacity(colorScheme == .dark ? 0 : DPElevation.card.shadowOpacity),
                radius: DPElevation.card.shadowRadius,
                y: DPElevation.card.shadowY
            )
    }
}

extension View {
    func diaPilotCard(cornerRadius: CGFloat = DPRadius.l) -> some View {
        modifier(DiaPilotCardModifier(cornerRadius: cornerRadius))
    }
}

extension ExpirationPresentation {
    var conciseText: String {
        switch self {
        case .noKnownExpiration: String(localized: "Unknown", locale: AppPreferences.localizationLocale)
        case let .daysRemaining(days): "\(days)"
        case .expiresToday: String(localized: "Today", locale: AppPreferences.localizationLocale)
        case .expired: String(localized: "Expired", locale: AppPreferences.localizationLocale)
        }
    }

    var fullText: String {
        switch self {
        case .noKnownExpiration:
            String(localized: "Expiration unknown", locale: AppPreferences.localizationLocale)
        case let .daysRemaining(days):
            if days == 1 {
                String(localized: "1 day left", locale: AppPreferences.localizationLocale)
            } else {
                String(localized: "\(days) days left", locale: AppPreferences.localizationLocale)
            }
        case .expiresToday:
            String(localized: "Expires today", locale: AppPreferences.localizationLocale)
        case .expired:
            String(localized: "Expired", locale: AppPreferences.localizationLocale)
        }
    }

    var statusColor: Color {
        switch self {
        case .noKnownExpiration: .secondary
        case let .daysRemaining(days): days <= 7 ? DPColor.warning : DPColor.primary
        case .expiresToday: DPColor.warning
        case .expired: DPColor.critical
        }
    }
}
