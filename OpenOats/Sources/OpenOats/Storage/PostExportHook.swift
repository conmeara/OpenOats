import Foundation

struct PostExportHookConfig: Sendable, Equatable {
    var isEnabled: Bool
    var command: String
    var timeoutSeconds: Int

    init(isEnabled: Bool, command: String, timeoutSeconds: Int = 60) {
        self.isEnabled = isEnabled
        self.command = command
        self.timeoutSeconds = max(1, timeoutSeconds)
    }

    var normalizedCommand: String {
        command.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var shouldRun: Bool {
        isEnabled && !normalizedCommand.isEmpty
    }
}

struct PostExportHookContext: Sendable {
    let sessionID: String
    let title: String?
    let startedAt: Date
    let markdownFileURL: URL
    let packageDirectoryURL: URL?
    let outputDirectoryURL: URL
}

struct PostExportHookResult: Sendable, Equatable {
    let exitCode: Int32
    let timedOut: Bool
    let stdout: String
    let stderr: String
    let duration: TimeInterval

    var succeeded: Bool {
        !timedOut && exitCode == 0
    }

    var userFacingFailure: String {
        if timedOut {
            return "Post-export hook timed out after \(Int(duration.rounded())) seconds."
        }

        let detail = stderr.isEmpty ? stdout : stderr
        if detail.isEmpty {
            return "Post-export hook exited with status \(exitCode)."
        }
        return "Post-export hook exited with status \(exitCode): \(detail)"
    }
}

enum PostExportHookRunner {
    private static let maxCapturedOutputCharacters = 4_000

    static func run(config: PostExportHookConfig, context: PostExportHookContext) -> PostExportHookResult? {
        guard config.shouldRun else { return nil }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", config.normalizedCommand]
        process.currentDirectoryURL = context.outputDirectoryURL

        var environment = ProcessInfo.processInfo.environment
        environment["OPENOATS_HOOK_RUN_ID"] = UUID().uuidString
        environment["OPENOATS_HOOK_EVENT"] = "markdown_exported"
        environment["OPENOATS_SESSION_ID"] = context.sessionID
        environment["OPENOATS_MEETING_TITLE"] = context.title ?? ""
        environment["OPENOATS_STARTED_AT"] = iso8601(context.startedAt)
        environment["OPENOATS_MARKDOWN_PATH"] = context.markdownFileURL.path
        environment["OPENOATS_EXPORT_DIR"] = context.outputDirectoryURL.path
        environment["OPENOATS_PACKAGE_DIR"] = context.packageDirectoryURL?.path ?? ""
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let stdoutData = CapturedOutputBuffer()
        let stderrData = CapturedOutputBuffer()
        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            stdoutData.appendAvailableData(from: handle)
        }
        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            stderrData.appendAvailableData(from: handle)
        }

        let startedAt = Date()
        do {
            try process.run()
        } catch {
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            return PostExportHookResult(
                exitCode: -1,
                timedOut: false,
                stdout: "",
                stderr: "Failed to start hook: \(error.localizedDescription)",
                duration: Date().timeIntervalSince(startedAt)
            )
        }

        let deadline = Date().addingTimeInterval(TimeInterval(config.timeoutSeconds))
        var timedOut = false
        while process.isRunning {
            if Date() >= deadline {
                timedOut = true
                process.terminate()
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        process.waitUntilExit()

        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil
        stdoutData.appendAvailableData(from: stdoutPipe.fileHandleForReading)
        stderrData.appendAvailableData(from: stderrPipe.fileHandleForReading)

        return PostExportHookResult(
            exitCode: process.terminationStatus,
            timedOut: timedOut,
            stdout: capturedOutput(stdoutData.data),
            stderr: capturedOutput(stderrData.data),
            duration: Date().timeIntervalSince(startedAt)
        )
    }

    private static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    private static func capturedOutput(_ data: Data) -> String {
        let raw = String(data: data, encoding: .utf8) ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxCapturedOutputCharacters else { return trimmed }
        let endIndex = trimmed.index(trimmed.startIndex, offsetBy: maxCapturedOutputCharacters)
        return String(trimmed[..<endIndex]) + "..."
    }
}

private final class CapturedOutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()

    var data: Data {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func appendAvailableData(from handle: FileHandle) {
        let available = handle.availableData
        guard !available.isEmpty else { return }
        lock.lock()
        storage.append(available)
        lock.unlock()
    }
}
