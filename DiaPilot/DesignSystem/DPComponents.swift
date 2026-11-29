import SwiftUI
import UIKit

// MARK: - Buttons

struct DPButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case tertiary
        case destructive
    }

    enum Size {
        case regular
        case compact
    }

    var kind: Kind = .primary
    var size: Size = .regular
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        DPButtonBody(configuration: configuration, kind: kind, size: size, fullWidth: fullWidth)
    }
}

/// Reads `isEnabled` from the environment, which is only reliable inside a view.
private struct DPButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: DPButtonStyle.Kind
    let size: DPButtonStyle.Size
    let fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(size == .regular ? DPFont.bodyEmphasis : DPFont.captionEmphasis)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, size == .regular ? DPSpacing.l : DPSpacing.m)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(minHeight: size == .regular ? 50 : 36)
            .background(background(pressed: configuration.isPressed), in: .rect(cornerRadius: DPRadius.m))
            .overlay {
                if kind == .secondary {
                    RoundedRectangle(cornerRadius: DPRadius.m)
                        .strokeBorder(DPColor.primary.opacity(0.35), lineWidth: 1)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(.rect(cornerRadius: DPRadius.m))
    }

    private var foreground: Color {
        switch kind {
        case .primary: DPColor.onPrimary
        case .secondary, .tertiary: DPColor.primary
        case .destructive: DPColor.critical
        }
    }

    private func background(pressed: Bool) -> Color {
        switch kind {
        case .primary: pressed ? DPColor.primaryStrong : DPColor.primary
        case .secondary: pressed ? DPColor.primarySoft : DPColor.surface
        case .tertiary: pressed ? DPColor.primarySoft : DPColor.primarySoft.opacity(0.7)
        case .destructive: pressed ? DPColor.criticalSoft.opacity(0.8) : DPColor.criticalSoft
        }
    }
}

extension ButtonStyle where Self == DPButtonStyle {
    static var dpPrimary: DPButtonStyle { DPButtonStyle(kind: .primary) }
    static var dpSecondary: DPButtonStyle { DPButtonStyle(kind: .secondary) }
    static var dpTertiary: DPButtonStyle { DPButtonStyle(kind: .tertiary) }
    static var dpDestructive: DPButtonStyle { DPButtonStyle(kind: .destructive) }

    static func dp(_ kind: DPButtonStyle.Kind, size: DPButtonStyle.Size = .regular, fullWidth: Bool = true) -> DPButtonStyle {
        DPButtonStyle(kind: kind, size: size, fullWidth: fullWidth)
    }
}

// MARK: - Cards and surfaces

struct DPCardModifier: ViewModifier {
    var padding: CGFloat = DPSpacing.l
    var cornerRadius: CGFloat = DPRadius.l
    var tint: Color?

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if let tint {
                    RoundedRectangle(cornerRadius: cornerRadius).fill(tint)
                }
            }
            .diaPilotCard(cornerRadius: cornerRadius)
    }
}

extension View {
    /// A padded surface card. Use for grouped content on the canvas background.
    func dpCard(padding: CGFloat = DPSpacing.l, cornerRadius: CGFloat = DPRadius.l) -> some View {
        modifier(DPCardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    /// Standard screen canvas: background color plus horizontal margins.
    func dpScreenPadding() -> some View {
        padding(.horizontal, DPSpacing.screen)
    }
}

// MARK: - Status

/// The single place that maps an occurrence status to color, symbol, and wording, so every
/// screen describes scheduled, logged, snoozed, skipped, and overdue the same way.
struct DoseStatusStyle {
    let title: String
    let systemImage: String
    let foreground: Color
    let background: Color

    init(_ status: DoseOccurrenceStatus) {
        let locale = AppPreferences.localizationLocale
        switch status {
        case .upcoming:
            title = String(localized: "Scheduled", locale: locale)
            systemImage = "clock"
            foreground = DPColor.primary
            background = DPColor.primarySoft
        case .due:
            title = String(localized: "Due now", locale: locale)
            systemImage = "bell.fill"
            foreground = DPColor.primary
            background = DPColor.primarySoft
        case .overdue:
            title = String(localized: "Overdue", locale: locale)
            systemImage = "exclamationmark.circle.fill"
            foreground = DPColor.warning
            background = DPColor.warningSoft
        case .notLogged:
            title = String(localized: "Not logged", locale: locale)
            systemImage = "circle.dashed"
            foreground = DPColor.neutral
            background = DPColor.neutralSoft
        case .logged:
            title = String(localized: "Logged", locale: locale)
            systemImage = "checkmark.circle.fill"
            foreground = DPColor.success
            background = DPColor.successSoft
        case .skipped:
            title = String(localized: "Skipped", locale: locale)
            systemImage = "forward.end.fill"
            foreground = DPColor.neutral
            background = DPColor.neutralSoft
        case let .snoozed(until):
            let time = until.formatted(.dateTime.hour().minute().locale(locale))
            title = String(localized: "Snoozed until \(time)", locale: locale)
            systemImage = "zzz"
            foreground = DPColor.snoozed
            background = DPColor.snoozedSoft
        }
    }
}

struct StatusBadge: View {
    let title: String
    let systemImage: String
    let foreground: Color
    let background: Color

    init(title: String, systemImage: String, foreground: Color, background: Color) {
        self.title = title
        self.systemImage = systemImage
        self.foreground = foreground
        self.background = background
    }

    init(status: DoseOccurrenceStatus) {
        let style = DoseStatusStyle(status)
        self.init(
            title: style.title,
            systemImage: style.systemImage,
            foreground: style.foreground,
            background: style.background
        )
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
        }
        .font(DPFont.micro)
        .labelStyle(.titleAndIcon)
        .foregroundStyle(foreground)
        .padding(.horizontal, DPSpacing.s)
        .padding(.vertical, DPSpacing.xs)
        .background(background, in: .capsule)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Typography helpers

/// A dose amount with its unit, given extra weight so it is never ambiguous.
struct DoseAmountText: View {
    let amount: Double
    let unit: DoseUnit
    var font: Font = DPFont.doseValueCompact

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DPSpacing.xs) {
            Text(amount, format: .number.precision(.fractionLength(0...2)))
                .font(font)
                .foregroundStyle(DPColor.textPrimary)
            Text(unit.displayName)
                .font(DPFont.captionEmphasis)
                .foregroundStyle(DPColor.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(amount: amount, unit: unit))
    }

    static func accessibilityText(amount: Double, unit: DoseUnit) -> String {
        "\(amount.formatted(.number.precision(.fractionLength(0...2)))) \(unit.displayName)"
    }
}

struct DPSectionHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DPSpacing.s) {
            VStack(alignment: .leading, spacing: DPSpacing.xxs) {
                Text(title)
                    .font(DPFont.sectionTitle)
                    .foregroundStyle(DPColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(DPFont.caption)
                        .foregroundStyle(DPColor.textSecondary)
                }
            }
            Spacer(minLength: DPSpacing.s)
            trailing()
        }
    }
}

extension DPSectionHeader where Trailing == EmptyView {
    init(title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = { EmptyView() }
    }
}

/// A tinted, rounded SF Symbol used as a leading icon in rows and cards.
struct DPIconTile: View {
    let systemName: String
    var tint: Color = DPColor.primary
    var background: Color = DPColor.primarySoft
    @ScaledMetric(relativeTo: .body) private var size = 36.0

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(background, in: .rect(cornerRadius: DPRadius.s + 2))
            .accessibilityHidden(true)
    }
}

// MARK: - Empty states and banners

struct DPEmptyState<Actions: View>: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: DPSpacing.m) {
            DPIconTile(systemName: systemImage)
                .scaleEffect(1.25)
                .padding(.bottom, DPSpacing.xs)
            Text(title)
                .font(DPFont.cardTitle)
                .multilineTextAlignment(.center)
            Text(message)
                .font(DPFont.caption)
                .foregroundStyle(DPColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            actions()
                .padding(.top, DPSpacing.xs)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DPSpacing.xl)
        .padding(.horizontal, DPSpacing.l)
        .diaPilotCard(cornerRadius: DPRadius.xl)
        .accessibilityElement(children: .contain)
    }
}

extension DPEmptyState where Actions == EmptyView {
    init(systemImage: String, title: LocalizedStringKey, message: LocalizedStringKey) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actions = { EmptyView() }
    }
}

struct DPBanner: View {
    enum Tone {
        case info
        case warning
        case critical
    }

    let tone: Tone
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: DPSpacing.m) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(foreground)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DPSpacing.xs) {
                Text(title)
                    .font(DPFont.bodyEmphasis)
                    .foregroundStyle(DPColor.textPrimary)
                Text(message)
                    .font(DPFont.caption)
                    .foregroundStyle(DPColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(.dp(.tertiary, size: .compact, fullWidth: false))
                        .padding(.top, DPSpacing.xs)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DPSpacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: .rect(cornerRadius: DPRadius.l))
        .overlay {
            RoundedRectangle(cornerRadius: DPRadius.l)
                .strokeBorder(foreground.opacity(0.25), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch tone {
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "xmark.octagon.fill"
        }
    }

    private var foreground: Color {
        switch tone {
        case .info: DPColor.primary
        case .warning: DPColor.warning
        case .critical: DPColor.critical
        }
    }

    private var background: Color {
        switch tone {
        case .info: DPColor.primarySoft
        case .warning: DPColor.warningSoft
        case .critical: DPColor.criticalSoft
        }
    }
}

/// A compact labeled value for summaries and analytics.
struct DPMetricTile: View {
    let title: String
    let value: String
    var unit: String?
    var footnote: String?
    var footnoteTint: Color = DPColor.textSecondary

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.xs) {
            Text(title)
                .font(DPFont.micro)
                .foregroundStyle(DPColor.textSecondary)
                .textCase(.uppercase)
                .lineLimit(2)
            HStack(alignment: .firstTextBaseline, spacing: DPSpacing.xs) {
                Text(value)
                    .font(DPFont.metricValue)
                    .foregroundStyle(DPColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit)
                        .font(DPFont.captionEmphasis)
                        .foregroundStyle(DPColor.textSecondary)
                }
            }
            if let footnote {
                Text(footnote)
                    .font(DPFont.micro)
                    .foregroundStyle(footnoteTint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DPSpacing.m)
        .background(DPColor.surface, in: .rect(cornerRadius: DPRadius.m))
        .overlay {
            RoundedRectangle(cornerRadius: DPRadius.m)
                .strokeBorder(DPColor.separator, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Feedback toast

/// A brief, non-blocking confirmation pinned to the bottom of the screen.
struct DPToast: View {
    let message: String
    let systemImage: String

    var body: some View {
        Label(message, systemImage: systemImage)
            .font(DPFont.bodyEmphasis)
            .foregroundStyle(DPColor.onPrimary)
            .padding(.horizontal, DPSpacing.l)
            .padding(.vertical, DPSpacing.m)
            .background(DPColor.textPrimary.opacity(0.92), in: .capsule)
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
            .accessibilityAddTraits(.isStaticText)
    }
}

private struct StoreFeedbackModifier: ViewModifier {
    let store: MedicationStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let feedback = store.feedback {
                    DPToast(message: feedback.message, systemImage: feedback.systemImage)
                        .padding(.bottom, DPSpacing.l)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .task(id: feedback.id) {
                            UIAccessibility.post(notification: .announcement, argument: feedback.message)
                            try? await Task.sleep(for: .seconds(2.2))
                            store.dismissFeedback()
                        }
                }
            }
            .dpAnimation(value: store.feedback)
            .sensoryFeedback(.success, trigger: store.feedback?.id) { _, newValue in newValue != nil }
    }
}

extension View {
    /// Shows the store's short confirmation messages as a toast, with haptic feedback
    /// and a VoiceOver announcement.
    func storeFeedbackToast(_ store: MedicationStore) -> some View {
        modifier(StoreFeedbackModifier(store: store))
    }
}
