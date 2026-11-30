import BabyphoneCore
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Baby side of pairing: a QR code to scan, and six digits for those who prefer typing.
struct BabyPairingView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = BabyPairingModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("pairing.title")
                    .font(Theme.heading(.title2))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                Text("pairing.baby.instructions")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)

                if let invitation = model.invitation {
                    if let code = QRCode.image(for: invitation.qrPayload) {
                        Image(uiImage: code)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 220)
                            .padding(12)
                            .background(.white, in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
                            .accessibilityLabel(Text("pairing.qr.accessibility"))
                    }
                    Card {
                        VStack(spacing: 6) {
                            Text("pairing.code.label")
                                .font(.footnote)
                                .foregroundStyle(Theme.secondaryText)
                            Text(invitation.code)
                                .font(.system(.largeTitle, design: .monospaced).weight(.bold))
                                .kerning(6)
                                .foregroundStyle(Theme.accent)
                                .accessibilityLabel(Text(invitation.code.map(String.init).joined(separator: " ")))
                                .accessibilityIdentifier("pairing.code")
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    ProgressView()
                        .padding(40)
                }

                if let problem = model.problem {
                    Text(problem == .localNetworkDenied ? "pairing.localNetworkDenied" : "pairing.error.wifiOff")
                        .font(.footnote)
                        .foregroundStyle(Theme.alert)
                        .multilineTextAlignment(.center)
                }
                Text("pairing.note")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)

                // Adding a second parent: going back keeps the first one. First pairing: going back changes role.
                Button(app.canCancelPairing ? "common.cancel" : "pairing.changeRole") {
                    Task { await app.cancelPairing() }
                }
                .font(.footnote.weight(.semibold))
                .frame(minHeight: Theme.minimumTouchTarget)
                .accessibilityIdentifier("pairing.changeRole")
            }
            .padding(20)
            .readableWidth()
        }
        .task {
            // Asked before the code shows, while the device is still in someone's hands: once paired,
            // monitoring starts by itself, and an alert nobody answers would hold it back all night.
            await BabyMonitorModel.requestCaptureAccess()
            guard !Task.isCancelled else { return }
            model.start { key in
                Task { await app.completePairing(as: .baby, with: key) }
            }
        }
        .onDisappear { model.stop() }
        #if DEBUG
        .onChange(of: model.invitation) { invitation in
            // In a two-device test session, the test types this code on the parent unit.
            if let invitation { TestHarness.report("code", invitation.code) }
        }
        #endif
    }
}

enum QRCode {
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard
            let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
            let rendered = CIContext().createCGImage(output, from: output.extent)
        else { return nil }
        return UIImage(cgImage: rendered)
    }
}
