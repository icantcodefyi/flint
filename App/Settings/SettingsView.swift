import FlintKit
import SwiftUI
import UIKit

struct SettingsView: View {
    @Bindable var status: KeyboardSetupStatus
    var onOpenSetup: () -> Void

    @State private var hasAnthropicKey: Bool = false
    @State private var anthropicDraft: String = ""
    @State private var hasMonidKey: Bool = false
    @State private var monidDraft: String = ""
    @State private var selectedModel: String = FlintSettings.defaultModel
    @State private var areaLabel: String = ""
    @State private var replayMode: Bool = false

    private let models: [(id: String, name: String)] = [
        ("claude-opus-5-5", "Claude Opus 5.5"),
        ("claude-sonnet-5-5", "Claude Sonnet 5.5"),
        ("claude-haiku-5-5", "Claude Haiku 5.5"),
    ]

    var body: some View {
        Form {
            keyboardSection
            apiKeysSection
            generationSection
            componentsSection
            privacySection
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            loadSettings()
            status.refresh()
        }
    }

    // MARK: - Sections

    private var keyboardSection: some View {
        Section {
            HStack {
                Text("Flint keyboard")
                Spacer()
                Text(status.isKeyboardEnabled ? "Enabled" : "Not enabled")
                    .foregroundStyle(status.isKeyboardEnabled ? .green : .secondary)
            }

            HStack {
                Text("Allow Full Access")
                Spacer()
                Text(status.hasFullAccess ? "Allowed" : "Needed")
                    .foregroundStyle(status.hasFullAccess ? .green : .secondary)
            }

            Button("Open Keyboard Settings") {
                status.openKeyboardSettings()
            }
            .tint(AppTheme.accent)

            Button("Setup Guide") {
                onOpenSetup()
            }
            .foregroundStyle(.primary)
        } header: {
            Text("Keyboard")
        }
    }

    private var apiKeysSection: some View {
        Section {
            keyRow(
                title: "Anthropic API key",
                placeholder: hasAnthropicKey ? "Replace saved key" : "sk-ant-...",
                isSaved: hasAnthropicKey,
                draft: $anthropicDraft,
                onSave: {
                    FlintSettings.anthropicKey = anthropicDraft
                    anthropicDraft = ""
                    hasAnthropicKey = !FlintSettings.anthropicKey.isEmpty
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                },
                onClear: {
                    FlintSettings.anthropicKey = ""
                    anthropicDraft = ""
                    hasAnthropicKey = false
                }
            )

            keyRow(
                title: "Monid API key",
                placeholder: hasMonidKey ? "Replace saved key" : "Enter Monid key",
                isSaved: hasMonidKey,
                draft: $monidDraft,
                onSave: {
                    FlintSettings.monidKey = monidDraft
                    monidDraft = ""
                    hasMonidKey = !FlintSettings.monidKey.isEmpty
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                },
                onClear: {
                    FlintSettings.monidKey = ""
                    monidDraft = ""
                    hasMonidKey = false
                }
            )
        } header: {
            Text("API keys")
        } footer: {
            Text("Stored in the shared Keychain for the keyboard and iMessage extensions. Saved keys are never shown again.")
        }
    }

    private var generationSection: some View {
        Section {
            Picker("Model", selection: $selectedModel) {
                ForEach(models, id: \.id) { model in
                    Text(model.name).tag(model.id)
                }
            }
            .onChange(of: selectedModel) { _, newValue in
                FlintSettings.model = newValue
            }

            HStack(spacing: 12) {
                Text("Your area")
                TextField("Indiranagar, Bengaluru", text: $areaLabel)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .onChange(of: areaLabel) { _, newValue in
                        FlintSettings.placeLabel = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
            }

            Toggle("Replay mode", isOn: $replayMode)
                .tint(AppTheme.accent)
                .onChange(of: replayMode) { _, newValue in
                    FlintSettings.replayMode = newValue
                }
        } header: {
            Text("Model and data")
        } footer: {
            Text("Your area is a rough label used for nearby place suggestions; Flint never requests GPS. Replay mode plays recorded streams offline.")
        }
    }

    private var componentsSection: some View {
        Section {
            NavigationLink("Component Gallery") {
                AppGalleryEntryView()
            }
        } header: {
            Text("Developer")
        }
    }

    private var privacySection: some View {
        Section {
            Text("Only the text you choose to send when you tap the spark leaves your phone. Keystrokes never do.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            Text("Privacy")
        }
    }

    // MARK: - Key Input Row (Never Exposes Stored Key)

    private func keyRow(
        title: String,
        placeholder: String,
        isSaved: Bool,
        draft: Binding<String>,
        onSave: @escaping () -> Void,
        onClear: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.body)
                Spacer()
                if isSaved {
                    Text("Key saved")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.14), in: Capsule())
                }
            }

            HStack(spacing: 8) {
                SecureField(placeholder, text: draft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(draft.wrappedValue.isEmpty ? .subheadline : .subheadline.monospaced())
                    .submitLabel(.done)
                    .onSubmit {
                        if !draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            onSave()
                        }
                    }

                if !draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("Save", action: onSave)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                        .buttonStyle(.plain)
                } else if isSaved {
                    Button("Remove", role: .destructive, action: onClear)
                        .font(.footnote)
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Load

    private func loadSettings() {
        // Never copy raw secrets into view state; only track presence.
        hasAnthropicKey = !FlintSettings.anthropicKey.isEmpty
        hasMonidKey = !FlintSettings.monidKey.isEmpty
        let storedModel = FlintSettings.model
        selectedModel = models.contains(where: { $0.id == storedModel }) ? storedModel : FlintSettings.defaultModel
        areaLabel = FlintSettings.placeLabel
        replayMode = FlintSettings.replayMode
    }
}
