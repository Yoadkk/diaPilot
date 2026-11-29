import SwiftUI
import UIKit

enum DiaPilotStyle {
    static let appPrimary = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.30, green: 0.56, blue: 1.00, alpha: 1)
            : UIColor(red: 0.08, green: 0.43, blue: 0.96, alpha: 1)
    })
    static let appPrimaryStrong = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.22, green: 0.49, blue: 0.96, alpha: 1)
            : UIColor(red: 0.00, green: 0.32, blue: 0.86, alpha: 1)
    })
    static let appPrimarySoft = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.10, green: 0.21, blue: 0.38, alpha: 1)
            : UIColor(red: 0.89, green: 0.94, blue: 1.00, alpha: 1)
    })
    static let appBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.065, green: 0.070, blue: 0.082, alpha: 1)
            : UIColor(red: 0.965, green: 0.973, blue: 0.988, alpha: 1)
    })
    static let appSurface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.115, green: 0.125, blue: 0.145, alpha: 1)
            : UIColor.white
    })
    static let appSecondarySurface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.15, green: 0.16, blue: 0.18, alpha: 1)
            : UIColor(red: 0.92, green: 0.95, blue: 0.98, alpha: 1)
    })
    static let appTextPrimary = Color(uiColor: .label)
    static let appTextSecondary = Color(uiColor: .secondaryLabel)
    static let appAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.25, green: 0.78, blue: 0.95, alpha: 1)
            : UIColor(red: 0.00, green: 0.60, blue: 0.86, alpha: 1)
    })
    static let orange = Color(red: 0.95, green: 0.52, blue: 0.12)
    static let border = Color.primary.opacity(0.075)
}

struct DiaPilotCardModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(DiaPilotStyle.appSurface, in: .rect(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(DiaPilotStyle.border, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.035), radius: 12, y: 5)
    }
}

extension View {
    func diaPilotCard(cornerRadius: CGFloat = 18) -> some View {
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
        case let .daysRemaining(days): days <= 7 ? DiaPilotStyle.orange : DiaPilotStyle.appPrimary
        case .expiresToday: DiaPilotStyle.orange
        case .expired: .red
        }
    }
}
