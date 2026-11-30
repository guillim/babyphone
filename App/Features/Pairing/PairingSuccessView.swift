import SwiftUI

/// Shown on the parent unit right after pairing: the one step that needed the
/// two phones together is done, and monitoring has no such limit.
struct PairingSuccessView: View {
    let onContinue: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(Theme.status)
            Text("pairing.success.title")
                .font(Theme.heading(.title2))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text("pairing.success.detail")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            Spacer()
            Button("pairing.success.continue", action: onContinue)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("pairing.continue")
        }
        .padding(20)
        .readableWidth()
    }
}
