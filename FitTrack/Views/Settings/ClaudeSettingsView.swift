import SwiftUI

/// Paste, test and remove the Anthropic API key. Stored only in the Keychain.
struct ClaudeSettingsView: View {
    @State private var keyText = ""
    @State private var maskedKey = KeychainService.maskedKey
    @State private var status: String?
    @State private var isTesting = false

    var body: some View {
        Form {
            Section {
                if let maskedKey {
                    LabeledContent("Saved key", value: maskedKey)
                }
                SecureField(maskedKey == nil ? "sk-ant-…" : "Replace key", text: $keyText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save to Keychain", action: save)
                    .disabled(keyText.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
            } header: {
                Text("Anthropic API key")
            } footer: {
                Text("Create a key at console.anthropic.com. It's stored in this iPhone's Keychain and only sent to api.anthropic.com.")
            }

            if maskedKey != nil {
                Section {
                    Button {
                        Task { await test() }
                    } label: {
                        HStack {
                            Text("Test connection")
                            if isTesting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(isTesting)
                    Button("Remove key", role: .destructive) {
                        KeychainService.deleteAPIKey()
                        maskedKey = nil
                        status = "Key removed."
                    }
                }
            }

            if let status {
                Section { Text(status).font(.subheadline) }
            }

            Section("Model") {
                LabeledContent("Model", value: ClaudeService.model)
                Text("Used for workout plans, weekly adjustments and meal estimates. If Claude declines a request, the API automatically retries it on a fallback model.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Claude API")
    }

    private func save() {
        do {
            try KeychainService.saveAPIKey(keyText)
            keyText = ""
            maskedKey = KeychainService.maskedKey
            status = "Saved."
        } catch {
            status = error.localizedDescription
        }
    }

    private func test() async {
        isTesting = true
        defer { isTesting = false }
        do {
            try await ClaudeService.shared.testConnection()
            status = "✅ Connected to Claude."
        } catch {
            status = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack { ClaudeSettingsView() }
}
