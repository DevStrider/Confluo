// The full-screen first screen: enter the one-time pairing code to get a session.
import SwiftUI
import UIKit

struct PairingView: View {
    let session: SessionModel
    /// The backend host from the build configuration, shown so testers know where they pair.
    let serverHost: String

    @State private var code = ""
    @State private var deviceName = UIDevice.current.name

    private var trimmedName: String { deviceName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canPair: Bool { PairingCode.isComplete(code) && !trimmedName.isEmpty && !session.isPairing }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    header
                }
                .listRowBackground(Color.clear)

                Section("Pairing code") {
                    TextField("XXXX-XXXX", text: $code)
                        .font(.title2.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .textContentType(.oneTimeCode)
                        .onChange(of: code) { _, newValue in
                            let formatted = PairingCode.format(newValue)
                            if formatted != newValue { code = formatted }
                        }
                        .accessibilityLabel("Pairing code")
                }

                Section {
                    TextField("Device name", text: $deviceName)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("Device name")
                } footer: {
                    Text("Shown in the backend's session list, so you can revoke this device later.")
                }

                Section {
                    LabeledContent("Server", value: serverHost)
                }

                if let message = session.errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await session.pair(code: code, deviceName: trimmedName) }
                    } label: {
                        HStack {
                            Spacer()
                            if session.isPairing {
                                ProgressView()
                            } else {
                                Text("Pair").bold()
                            }
                            Spacer()
                        }
                    }
                    .disabled(!canPair)
                }
            }
            .navigationTitle("Welcome")
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "link.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Pair this device")
                .font(.title2.bold())
            Text("Ask a team member to run `npm run pair` on the backend, then enter the 8-character code it prints. Codes expire after 10 minutes.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}
