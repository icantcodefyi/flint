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

    @State private var sample1: String = ""
    @State private var sample2: String = ""
    @State private var sample3: String = ""

    @State private var latestReceipt: FlintReceipt? = nil
    @State private var recentCount: Int = 0

    private let models: [(id: String, name: String)] = [
        ("claude-opus-5-5", "Claude Opus 5.5"),
        ("claude-sonnet-5-5", "Claude Sonnet 5.5"),
        ("claude-haiku-5-5", "Claude Haiku 5.5"),
    ]

    var body: some View {
        Form {
            keyboardSection
            howYouTextSection
            privacyAndActivitySection
            generationSection
            apiKeysSection
            componentsSection
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
            loadSettings()
            status.refresh()
        }
    }

    // MARK: - Keyboard Status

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
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                status.openKeyboardSettings()
            }
            .tint(AppTheme.accent)

            Button("Setup Guide") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onOpenSetup()
            }
            .foregroundStyle(.primary)
        } header: {
            Text("Keyboard")
        }
    }

    // MARK: - How You Text (3 Sample Messages Stored in App Group)

    private var howYouTextSection: some View {
        Section {
            TextField("e.g. sat 8:30 works, in?", text: $sample1)
                .textInputAutocapitalization(.never)
                .onChange(of: sample1) { _, _ in persistSamples() }

            TextField("e.g. running 10 late, traffic on 100ft rd", text: $sample2)
                .textInputAutocapitalization(.never)
                .onChange(of: sample2) { _, _ in persistSamples() }

            TextField("e.g. split looks good, send gpay", text: $sample3)
                .textInputAutocapitalization(.never)
                .onChange(of: sample3) { _, _ in persistSamples() }
        } header: {
            Text("How you text")
        } footer: {
            Text("Up to three samples stored on this iPhone in the shared app group and sent to Claude with requests so Flint matches your casing and punctuation. Never sent to Monid.")
        }
    }

    // MARK: - Privacy, Last Request Receipt & Recents

    private var privacyAndActivitySection: some View {
        Section {
            if let receipt = latestReceipt {
                NavigationLink {
                    LastRequestReceiptView(receipt: receipt) {
                        FlintReceipt.clear()
                        latestReceipt = nil
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Last request")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(Self.formatCost(receipt.costUSD))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        Text(receipt.text)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Text(receiptToolsSummary(receipt))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 2)
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Last request")
                        Spacer()
                        Text("None yet")
                            .foregroundStyle(.secondary)
                    }
                    Text("Shows the exact text sent, Monid tools called, and tool cost.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recent screens")
                    Text(recentCount == 0
                         ? "Stored on device for 24 hours"
                         : "\(recentCount) saved · expires after 24 hours")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Clear", role: .destructive) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    FlintRecents.clear()
                    recentCount = 0
                }
                .font(.subheadline.weight(.medium))
                .disabled(recentCount == 0)
            }
        } header: {
            Text("Privacy and receipts")
        } footer: {
            Text("Flint reads your draft only when you tap the spark, and never presses send — you do. Claude receives your request and draft, a copied message only if you tap it, app, locale/time, area, up to three \"How you text\" samples, and on follow-ups up to 12 earlier turns plus your choices. Monid receives lookup details only (place, weather, or movie queries — no chat text). Stored on this iPhone only: recent screens (24 h), the last request receipt, your samples, and settings.")
        }
    }

    // MARK: - Model & Data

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

    // MARK: - API Keys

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

    // MARK: - Developer

    private var componentsSection: some View {
        Section {
            NavigationLink("Component Gallery") {
                AppGalleryEntryView()
            }
        } header: {
            Text("Developer")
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

    // MARK: - Helpers

    private func loadSettings() {
        // Never copy raw secrets into view state; only track presence.
        hasAnthropicKey = !FlintSettings.anthropicKey.isEmpty
        hasMonidKey = !FlintSettings.monidKey.isEmpty
        let storedModel = FlintSettings.model
        selectedModel = models.contains(where: { $0.id == storedModel }) ? storedModel : FlintSettings.defaultModel
        areaLabel = FlintSettings.placeLabel
        replayMode = FlintSettings.replayMode

        let samples = FlintSettings.textSamples
        sample1 = samples.indices.contains(0) ? samples[0] : ""
        sample2 = samples.indices.contains(1) ? samples[1] : ""
        sample3 = samples.indices.contains(2) ? samples[2] : ""

        latestReceipt = FlintReceipt.latest
        recentCount = FlintRecents.cards.count
    }

    private func persistSamples() {
        let cleaned = [sample1, sample2, sample3]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        FlintSettings.textSamples = cleaned
    }

    private func receiptToolsSummary(_ receipt: FlintReceipt) -> String {
        if receipt.tools.isEmpty {
            return "No Monid tools called"
        }
        return receipt.tools.joined(separator: " · ")
    }

    static func formatCost(_ usd: Decimal) -> String {
        if usd <= 0 {
            return "$0.00"
        }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.currencySymbol = "$"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 4
        return formatter.string(from: usd as NSDecimalNumber) ?? "$\(usd)"
    }
}

// MARK: - Last Request Receipt Detail View

private struct LastRequestReceiptView: View {
    let receipt: FlintReceipt
    let onClear: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                Text(receipt.text)
                    .font(.body)
                    .textSelection(.enabled)

                HStack {
                    Text("Time")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(receipt.date, style: .time)
                        .monospacedDigit()
                }

                if let surface = receipt.context?.surface {
                    HStack {
                        Text("Surface")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(surfaceLabel(surface))
                    }
                }

                if let place = receipt.context?.place, !place.isEmpty {
                    HStack {
                        Text("Area")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(place)
                    }
                }
            } header: {
                Text("Text sent to Claude")
            }

            Section {
                if receipt.tools.isEmpty {
                    Text("No Monid tools were called for this screen.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(receipt.tools.enumerated()), id: \.offset) { _, tool in
                        Text(tool)
                            .font(.subheadline)
                    }
                }

                HStack {
                    Text("Monid cost")
                    Spacer()
                    Text(SettingsView.formatCost(receipt.costUSD))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                }
            } header: {
                Text("Monid data")
            } footer: {
                Text("Every Monid run checks price upfront and enforces a $0.05 per-screen budget cap.")
            }

            if !receipt.textSamples.isEmpty {
                Section {
                    ForEach(Array(receipt.textSamples.enumerated()), id: \.offset) { _, sample in
                        Text(sample)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Style samples included")
                }
            }

            Section {
                Button("Clear receipt", role: .destructive) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onClear()
                    dismiss()
                }
            }
        }
        .navigationTitle("Last request")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func surfaceLabel(_ surface: FlintSurface) -> String {
        switch surface {
        case .keyboard: "Keyboard"
        case .messages: "iMessage"
        case .app: "Playground"
        }
    }
}
