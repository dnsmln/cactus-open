import SwiftUI

// MARK: - Tip content

enum EducationMoment: String, Identifiable {
    case firstRule
    case firstPause
    case firstResume
    case cannotRemoveFromActive
    case unsavedActiveRuleChanges

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstRule:                  return Copy.Education.firstRuleTitle
        case .firstPause:                 return Copy.Education.firstPauseTitle
        case .firstResume:                return Copy.Education.firstResumeTitle
        case .cannotRemoveFromActive:     return Copy.Education.cannotRemoveFromActiveTitle
        case .unsavedActiveRuleChanges:   return Copy.Education.unsavedActiveRuleChangesTitle
        }
    }

    var body: String {
        switch self {
        case .firstRule:                  return Copy.Education.firstRuleBody
        case .firstPause:                 return ""
        case .firstResume:                return Copy.Education.firstResumeBody
        case .cannotRemoveFromActive:     return Copy.Education.cannotRemoveFromActiveBody
        case .unsavedActiveRuleChanges:   return Copy.Education.unsavedActiveRuleChangesBody
        }
    }

    var actionLabel: String? {
        switch self {
        case .unsavedActiveRuleChanges:   return Copy.Education.saveChanges
        default:                          return nil
        }
    }

    var dismissLabel: String {
        switch self {
        case .unsavedActiveRuleChanges: return Copy.Education.discardChanges
        default:                        return Copy.Education.dismissDefault
        }
    }
}

// MARK: - Sheet

struct EducationSheet: View {
    let moment: EducationMoment
    let onDismiss: () -> Void
    var budgetMinutes: Int = 5
    var onAction: (() -> Void)? = nil

    private var titleText: String { moment.title }

    private var bodyText: String {
        if moment == .firstPause {
            return Copy.Education.firstPauseBody(minutes: budgetMinutes)
        }
        return moment.body
    }

    /// Full-width Liquid Glass pill. Same material and press behaviour as the
    /// break pills — only the geometry differs, since these are stacked sheet
    /// CTAs rather than a floating button.
    private func sheetButtonLabel(_ text: String) -> some View {
        Text(text)
            .font(.value)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 56)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // Content
            VStack(alignment: .leading, spacing: 12) {
                Text(titleText)
                    .font(.display)
                    .foregroundStyle(.white)

                Text(bodyText)
                    .font(.prose)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            // Buttons
            VStack(spacing: 10) {
                if let label = moment.actionLabel {
                    Button {
                        onAction?()
                    } label: {
                        sheetButtonLabel(label)
                    }
                    .buttonStyle(GlassButtonStyle(tint: Color.c000, glassTint: Color.c100))

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onDismiss()
                    } label: {
                        sheetButtonLabel(moment.dismissLabel)
                    }
                    .buttonStyle(GlassButtonStyle())
                } else {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onDismiss()
                    } label: {
                        sheetButtonLabel(moment.dismissLabel)
                    }
                    .buttonStyle(GlassButtonStyle(tint: Color.c000, glassTint: Color.c100))
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.c000)
        // .medium is the resting size; .large keeps the content reachable when
        // Dynamic Type inflates the title/body past what .medium can hold.
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .preferredColorScheme(.dark)
    }
}
