import SwiftUI

extension Session {
    var countdown: String {
        String(format: "%d:%02d", secondsRemaining / 60, secondsRemaining % 60)
    }

    var remainingDescription: String {
        let unit = secondsRemaining == 1 ? "second" : "seconds"
        return "\(secondsRemaining) \(unit) until automatic stop"
    }
}

/// Keep time extensions physically separate from the checkbox and the approval button.
struct ReviewCountdown: View {
    let session: Session

    var body: some View {
        let warning = session.warningActive
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: warning ? "exclamationmark.triangle.fill" : "timer")
                    .foregroundStyle(warning ? Color.orange : .flight)
                Text(warning ? "Stopping soon" : "Auto-stop in")
                Text(session.countdown).font(.body.monospacedDigit().bold())
            }
            .font(.callout.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(warning ? "Stopping soon" : "Review timer")
            .accessibilityValue(session.remainingDescription)
            .accessibilityIdentifier("review.countdown")
            Spacer(minLength: 0)
            if session.awaitingReview {
                let ticket = session.ticket
                ReviewActionButton(
                    title: "Continue reviewing", identifier: "review.continue",
                    help: "Restart the two-minute timer and clear confirmation. No approval, upload or input."
                ) { [weak session] in session?.continueReviewing(ticket) }
                .fixedSize().id(ticket)
            } else if session.paused {
                Text("Resume resets the timer").font(.callout)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(warning ? Color.orange.opacity(0.14) : Color.flight.opacity(0.055),
                    in: RoundedRectangle(cornerRadius: 10))
    }
}

/// A native accessibility Press action. Callers bind each instance to the
/// selection or approval ticket visible when it was presented.
struct ReviewActionButton: NSViewRepresentable {
    let title: String
    let identifier: String
    let help: String
    var label: String? = nil
    let action: () -> Void

    final class Button: NSButton {
        var invoke: (() -> Void)?
        @objc func performReviewAction() { invoke?() }

        override func accessibilityPerformPress() -> Bool {
            guard isEnabled, window != nil, !isHiddenOrHasHiddenAncestor else { return false }
            return sendAction(action, to: target)
        }
    }

    func makeNSView(context: Context) -> Button {
        let button = Button()
        button.bezelStyle = .rounded
        button.setButtonType(.momentaryPushIn)
        button.setAccessibilityElement(true)
        button.setAccessibilityRole(.button)
        button.target = button
        button.action = #selector(Button.performReviewAction)
        updateNSView(button, context: context)
        return button
    }

    func updateNSView(_ button: Button, context: Context) {
        button.title = title
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityLabel(label ?? title)
        button.setAccessibilityIdentifier(identifier)
        button.setAccessibilityHelp(help)
        button.toolTip = help
        button.invoke = action
    }
}
