import SwiftUI

struct OnboardingView: View {
    @Binding var isPresented: Bool
    @State private var currentStep = 0

    private let steps: [(icon: String, title: String, body: String)] = [
        (
            "waveform.circle",
            "Welcome to OpenOats",
            "A local-first meeting capture tool that records or imports meetings, transcribes them on your Mac, and writes clean Markdown notes."
        ),
        (
            "text.quote",
            "Transcribe First",
            "You can start with transcription only. Ollama, API keys, and AI suggestions are optional add-ons, not setup blockers."
        ),
        (
            "tray.and.arrow.down",
            "Obsidian Inbox",
            "Choose your vault inbox and OpenOats will export each meeting as a Markdown file you own."
        ),
        (
            "terminal",
            "Optional Local Hooks",
            "After export, OpenOats can run a local command so Codex, Claude, or your own scripts can summarize and file the note."
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            // Icon
            Image(systemName: steps[currentStep].icon)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Color.accentTeal)
                .frame(height: 52)
                .id(currentStep) // force transition on change

            Spacer().frame(height: 20)

            // Title
            Text(steps[currentStep].title)
                .font(.system(size: 16, weight: .semibold))
                .multilineTextAlignment(.center)

            Spacer().frame(height: 10)

            // Body
            Text(steps[currentStep].body)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            // Dots
            HStack(spacing: 8) {
                ForEach(0..<steps.count, id: \.self) { i in
                    Circle()
                        .fill(i == currentStep ? Color.accentTeal : Color.secondary.opacity(0.3))
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.bottom, 20)

            // Buttons
            HStack {
                Button("Skip") {
                    finish()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

                Spacer()

                Button {
                    if currentStep < steps.count - 1 {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            currentStep += 1
                        }
                    } else {
                        finish()
                    }
                } label: {
                    Text(currentStep < steps.count - 1 ? "Next" : "Get Started")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(Color.accentTeal, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }

    private func finish() {
        withAnimation(.easeOut(duration: 0.2)) {
            isPresented = false
        }
    }
}
