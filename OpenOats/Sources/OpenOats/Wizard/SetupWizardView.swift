import AppKit
import AVFoundation
import SwiftUI

/// First-run setup for the local-first fork.
struct SetupWizardView: View {
    @Binding var isPresented: Bool
    let settings: SettingsStore
    let isReconfiguration: Bool

    @State private var transcriptProfile: TranscriptProfile = .english
    @State private var micPermission: MicPermissionStatus = .notDetermined
    @State private var hasSeededProfile = false

    init(
        isPresented: Binding<Bool>,
        settings: SettingsStore,
        isReconfiguration: Bool = false
    ) {
        self._isPresented = isPresented
        self.settings = settings
        self.isReconfiguration = isReconfiguration
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Image(systemName: "waveform")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(Color.accentTeal)

                Text(isReconfiguration ? "Review Capture Setup" : "Set Up OpenOats")
                    .font(.system(size: 20, weight: .semibold))

                Text("Record or import a meeting, transcribe it locally, and write Markdown to your Obsidian inbox. AI stays optional.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 380)
            }
            .padding(.top, 30)
            .padding(.horizontal, 32)

            Spacer().frame(height: 24)

            ScrollView {
                VStack(spacing: 14) {
                    setupCard(icon: "tray.and.arrow.down", title: "Obsidian inbox") {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Text(settings.notesFolderPath)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                Button("Choose...") {
                                    chooseNotesFolder()
                                }
                                .font(.system(size: 12, weight: .medium))
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            Text("New transcripts and meeting notes export here as Markdown.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    setupCard(icon: "dot.radiowaves.left.and.right", title: "Local transcription") {
                        VStack(alignment: .leading, spacing: 10) {
                            Picker("Speech model", selection: $transcriptProfile) {
                                ForEach(TranscriptProfile.allCases) { profile in
                                    Text(profile.title).tag(profile)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()

                            Text(transcriptProfile.detail)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }

                    setupCard(icon: "terminal", title: "Optional local hook") {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("Run command after Markdown export", isOn: postExportHookEnabled)
                                .font(.system(size: 12, weight: .medium))

                            if settings.postExportHookEnabled {
                                TextField(
                                    "codex exec --ask-for-approval never \"summarize $OPENOATS_MARKDOWN_PATH\"",
                                    text: postExportHookCommand
                                )
                                .font(.system(size: 11, design: .monospaced))
                                .textFieldStyle(.roundedBorder)

                                HStack {
                                    Text("Timeout")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Stepper(
                                        "\(settings.postExportHookTimeoutSeconds)s",
                                        value: postExportHookTimeout,
                                        in: 1...600,
                                        step: 5
                                    )
                                    .font(.system(size: 11))
                                }
                            } else {
                                Text("Leave this off until you want Codex, Claude, or a script to organize exported notes.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    setupCard(icon: "mic", title: "Microphone access") {
                        micPermissionSection
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)

            Spacer().frame(height: 8)

            HStack(spacing: 10) {
                Button("Open Settings") {
                    withAnimation(.easeOut(duration: 0.2)) {
                        isPresented = false
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                    }
                }
                .font(.system(size: 12))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Spacer()

                Button {
                    completeSetup()
                } label: {
                    Text(isReconfiguration ? "Save Setup" : "Start Capturing")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(Color.accentTeal, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
        .accessibilityIdentifier("wizard.root")
        .onAppear {
            seedProfileIfNeeded()
            refreshMicPermission()
        }
    }

    private var postExportHookEnabled: Binding<Bool> {
        Binding(
            get: { settings.postExportHookEnabled },
            set: { settings.postExportHookEnabled = $0 }
        )
    }

    private var postExportHookCommand: Binding<String> {
        Binding(
            get: { settings.postExportHookCommand },
            set: { settings.postExportHookCommand = $0 }
        )
    }

    private var postExportHookTimeout: Binding<Int> {
        Binding(
            get: { settings.postExportHookTimeoutSeconds },
            set: { settings.postExportHookTimeoutSeconds = $0 }
        )
    }

    @ViewBuilder
    private func setupCard<Content: View>(
        icon: String,
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(Color.accentTeal)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))

                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.14), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var micPermissionSection: some View {
        switch micPermission {
        case .authorized:
            statusLine(icon: "checkmark.circle.fill", color: .green, text: "Microphone access granted.")

        case .notDetermined:
            HStack(alignment: .center, spacing: 10) {
                Text("Grant access now, or OpenOats can ask again before your first recording.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button("Grant") {
                    Task { await requestMicPermission() }
                }
                .font(.system(size: 12, weight: .medium))
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

        case .denied, .restricted:
            VStack(alignment: .leading, spacing: 8) {
                statusLine(icon: "exclamationmark.triangle.fill", color: .orange, text: "Microphone access is blocked in macOS settings.")

                HStack(spacing: 8) {
                    Button("Open System Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Check Again") {
                        refreshMicPermission()
                    }
                    .font(.system(size: 12, weight: .medium))
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    private func statusLine(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.system(size: 12))

            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private func chooseNotesFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose the Obsidian inbox for meeting Markdown"

        if panel.runModal() == .OK, let url = panel.url {
            settings.notesFolderPath = url.path
            settings.saveNotesFolderBookmark(from: url)
        }
    }

    private func seedProfileIfNeeded() {
        guard !hasSeededProfile else { return }
        hasSeededProfile = true

        if settings.transcriptionModel == .parakeetV3 || settings.transcriptionLocale.isEmpty {
            transcriptProfile = .multilingual
        } else {
            transcriptProfile = .english
        }
    }

    private func refreshMicPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            micPermission = .authorized
        case .notDetermined:
            micPermission = .notDetermined
        case .denied:
            micPermission = .denied
        case .restricted:
            micPermission = .restricted
        @unknown default:
            micPermission = .denied
        }
    }

    private func requestMicPermission() async {
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        micPermission = granted ? .authorized : .denied
    }

    private func completeSetup() {
        settings.transcriptionModel = transcriptProfile.model
        settings.transcriptionLocale = transcriptProfile.locale
        settings.suggestionPanelEnabled = false
        settings.meetingAutoDetectEnabled = true
        settings.hasShownAutoDetectExplanation = true

        let notesURL = URL(fileURLWithPath: settings.notesFolderPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: notesURL, withIntermediateDirectories: true)

        withAnimation(.easeOut(duration: 0.2)) {
            isPresented = false
        }
    }
}

private enum TranscriptProfile: String, CaseIterable, Identifiable {
    case english
    case multilingual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .english:
            "English"
        case .multilingual:
            "Multilingual"
        }
    }

    var detail: String {
        switch self {
        case .english:
            "Uses Parakeet TDT v2 locally. No AI runtime, API key, or cloud transcription is required."
        case .multilingual:
            "Uses Parakeet TDT v3 locally for multilingual meetings. No AI runtime, API key, or cloud transcription is required."
        }
    }

    var model: TranscriptionModel {
        switch self {
        case .english:
            .parakeetV2
        case .multilingual:
            .parakeetV3
        }
    }

    var locale: String {
        switch self {
        case .english:
            "en-US"
        case .multilingual:
            ""
        }
    }
}
