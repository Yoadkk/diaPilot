import SwiftUI
import UIKit

enum DiaPilotStyle {
    static let canvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.055, green: 0.055, blue: 0.052, alpha: 1)
            : UIColor(red: 0.975, green: 0.968, blue: 0.946, alpha: 1)
    })
    static let card = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.115, green: 0.115, blue: 0.120, alpha: 1)
            : UIColor(red: 0.995, green: 0.992, blue: 0.982, alpha: 1)
    })
    static let teal = Color(red: 0.00, green: 0.56, blue: 0.49)
    static let tealSoft = Color(red: 0.88, green: 0.96, blue: 0.94)
    static let purple = Color(red: 0.45, green: 0.27, blue: 0.72)
    static let orange = Color(red: 0.95, green: 0.52, blue: 0.12)
    static let border = Color.primary.opacity(0.075)
}

struct DiaPilotCardModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(DiaPilotStyle.card, in: .rect(cornerRadius: cornerRadius))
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
        case .noKnownExpiration: "Unknown"
        case let .daysRemaining(days): "\(days)"
        case .expiresToday: "Today"
        case .expired: "Expired"
        }
    }

    var fullText: String {
        switch self {
        case .noKnownExpiration: "Expiration unknown"
        case let .daysRemaining(days): "\(days) day\(days == 1 ? "" : "s") left"
        case .expiresToday: "Expires today"
        case .expired: "Expired"
        }
    }

    var statusColor: Color {
        switch self {
        case .noKnownExpiration: .secondary
        case let .daysRemaining(days): days <= 7 ? DiaPilotStyle.orange : DiaPilotStyle.teal
        case .expiresToday: DiaPilotStyle.orange
        case .expired: .red
        }
    }
}
