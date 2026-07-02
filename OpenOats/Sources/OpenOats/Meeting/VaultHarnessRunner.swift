import Foundation
import UserNotifications

/// Runs the user's agent harness (Claude Code, Codex, or any command) against
/// the vault after a transcript export, then posts a notification with the
/// outcome. The HUD never talks to a model itself — it invokes the harness
/// the user already has, working in the vault directory.
enum VaultHarnessRunner {

    /// Kick off the configured harness command after a successful vault
    /// export. Fire-and-forget: the process runs detached from the session
    /// lifecycle and reports through a user notification when it finishes.
    @MainActor
    static func runIfEnabled(settings: AppSettings, exportedFileURL: URL, sessionTitle: String?) {
        guard settings.vaultExportEnabled, settings.vaultHarnessEnabled else { return }
        let command = settings.vaultHarnessCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else {
            Log.vault.warning("Vault harness enabled but no command configured")
            return
        }
        let vaultPath = (settings.vaultPath as NSString).expandingTildeInPath
        let title = sessionTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayTitle = title.isEmpty ? "Meeting" : title

        Task.detached(priority: .utility) {
            let result = await run(command: command, vaultPath: vaultPath, exportedFile: exportedFileURL.path)
            await notify(result: result, meetingTitle: displayTitle)
        }
    }

    // MARK: - Process

    struct RunResult: Sendable {
        let succeeded: Bool
        let exitCode: Int32
        let outputTail: String
    }

    /// Runs the command through a login shell so the user's PATH (claude,
    /// codex, pi) resolves, with the vault as the working directory. The
    /// exported file's path is available to the command as $VAULT_EXPORTED_FILE.
    static func run(command: String, vaultPath: String, exportedFile: String) async -> RunResult {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-l", "-c", command]
            process.currentDirectoryURL = URL(fileURLWithPath: vaultPath, isDirectory: true)
            var env = ProcessInfo.processInfo.environment
            env["VAULT_EXPORTED_FILE"] = exportedFile
            process.environment = env

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            process.terminationHandler = { proc in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8) ?? ""
                let tail = String(output.suffix(400)).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: RunResult(
                    succeeded: proc.terminationStatus == 0,
                    exitCode: proc.terminationStatus,
                    outputTail: tail
                ))
            }

            do {
                try process.run()
                Log.vault.info("Vault harness started: \(command, privacy: .public)")
            } catch {
                Log.vault.error("Vault harness failed to launch: \(error, privacy: .public)")
                process.terminationHandler = nil
                continuation.resume(returning: RunResult(
                    succeeded: false,
                    exitCode: -1,
                    outputTail: "Failed to launch: \(error.localizedDescription)"
                ))
            }
        }
    }

    // MARK: - Notification

    private static func notify(result: RunResult, meetingTitle: String) async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else {
            Log.vault.info("Vault harness finished (exit \(result.exitCode)); notifications not authorized")
            return
        }

        let content = UNMutableNotificationContent()
        if result.succeeded {
            content.title = "\(meetingTitle) · filed"
            content.body = result.outputTail.isEmpty
                ? "Transcript swept into your vault."
                : lastMeaningfulLine(of: result.outputTail)
        } else {
            content.title = "Vault sweep failed"
            content.body = result.outputTail.isEmpty
                ? "The harness exited with code \(result.exitCode). Transcript is safe in 00 Inbox."
                : "Exit \(result.exitCode): \(lastMeaningfulLine(of: result.outputTail)) — transcript is safe in 00 Inbox."
        }
        content.sound = nil

        let request = UNNotificationRequest(
            identifier: "vault-harness-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await center.add(request)
        Log.vault.info("Vault harness finished: exit \(result.exitCode)")
    }

    static func lastMeaningfulLine(of output: String) -> String {
        let lines = output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let line = lines.last ?? output
        return line.count > 160 ? String(line.prefix(160)) + "…" : line
    }
}
