import Foundation

/// Exports finished meeting transcripts into a Vault notes folder as plain
/// Markdown with Vault schema frontmatter, landing in `00 Inbox` so the
/// user's agent (via the `/vault sweep` skill) can distill and file them.
///
/// The vault is a plain folder — this service writes one file and touches
/// nothing else. Filing, summarizing, and linking are the agent's job.
enum VaultExportService {

    // MARK: - Public API

    /// Export the session transcript to the vault's inbox if the integration
    /// is enabled. Called at session end. Returns the written file URL so the
    /// harness runner can reference it, or nil if disabled/failed/empty.
    @MainActor
    @discardableResult
    static func exportIfEnabled(
        settings: AppSettings,
        sessionIndex: SessionIndex,
        utterances: [Utterance]
    ) -> URL? {
        guard settings.vaultExportEnabled else { return nil }
        let vaultPath = settings.vaultPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !vaultPath.isEmpty else {
            Log.vault.warning("Vault export enabled but no vault path configured")
            return nil
        }
        guard !utterances.isEmpty else {
            Log.vault.info("Vault export skipped: empty session")
            return nil
        }

        let vaultURL = URL(fileURLWithPath: (vaultPath as NSString).expandingTildeInPath, isDirectory: true)
        guard FileManager.default.fileExists(atPath: vaultURL.path) else {
            Log.vault.error("Vault export failed: vault path does not exist: \(vaultURL.path, privacy: .public)")
            return nil
        }

        let inboxURL = vaultURL.appendingPathComponent("00 Inbox", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: inboxURL, withIntermediateDirectories: true)
        } catch {
            Log.vault.error("Vault export failed creating inbox: \(error, privacy: .public)")
            return nil
        }

        let content = buildMarkdown(sessionIndex: sessionIndex, utterances: utterances)
        let fileURL = availableFileURL(in: inboxURL, sessionIndex: sessionIndex)
        do {
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            Log.vault.info("Vault export wrote \(fileURL.lastPathComponent, privacy: .public)")
            return fileURL
        } catch {
            Log.vault.error("Vault export write failed: \(error, privacy: .public)")
            return nil
        }
    }

    // MARK: - Markdown

    static func buildMarkdown(sessionIndex: SessionIndex, utterances: [Utterance]) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateStr = dateFormatter.string(from: sessionIndex.startedAt)

        let title = displayTitle(for: sessionIndex)
        var fm = "---\n"
        fm += "type: Source\n"
        fm += "status: needs-review\n"
        fm += "date: \(dateStr)\n"
        if let app = sessionIndex.meetingApp, !app.isEmpty {
            fm += "meeting-app: \(yamlSafe(app))\n"
        }
        if let engine = sessionIndex.engine, !engine.isEmpty {
            fm += "transcribed-with: \(yamlSafe(engine))\n"
        }
        fm += "captured-by: Vault HUD\n"
        fm += "session-id: \(sessionIndex.id)\n"
        fm += "---\n\n"

        var body = "# \(title)\n\n"
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm:ss"
        for u in utterances {
            let ts = timeFormatter.string(from: u.timestamp)
            let text = (u.cleanedText ?? u.text).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            body += "[\(ts)] **\(u.speaker.displayLabel):** \(text)\n\n"
        }
        return fm + body
    }

    static func displayTitle(for sessionIndex: SessionIndex) -> String {
        let trimmed = sessionIndex.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Meeting" : trimmed
    }

    // MARK: - Helpers

    /// `00 Inbox/YYYY-MM-DD <title>.md`, appending the start time when a file
    /// with that name already exists so nothing is ever overwritten.
    private static func availableFileURL(in inbox: URL, sessionIndex: SessionIndex) -> URL {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateStr = dateFormatter.string(from: sessionIndex.startedAt)
        let base = "\(dateStr) \(sanitizeFilename(displayTitle(for: sessionIndex)))"

        let candidate = inbox.appendingPathComponent("\(base).md")
        if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }

        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HHmm"
        let timed = inbox.appendingPathComponent("\(base) \(timeFormatter.string(from: sessionIndex.startedAt)).md")
        if !FileManager.default.fileExists(atPath: timed.path) { return timed }

        var n = 2
        while true {
            let numbered = inbox.appendingPathComponent("\(base) (\(n)).md")
            if !FileManager.default.fileExists(atPath: numbered.path) { return numbered }
            n += 1
        }
    }

    static func sanitizeFilename(_ name: String) -> String {
        var s = name
        for ch in ["/", ":", "\\", "|", "\"", "<", ">", "?", "*", "[", "]", "#", "^"] {
            s = s.replacingOccurrences(of: ch, with: "-")
        }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count > 80 { s = String(s.prefix(80)).trimmingCharacters(in: .whitespaces) }
        return s.isEmpty ? "Meeting" : s
    }

    private static func yamlSafe(_ value: String) -> String {
        let needsQuoting = value.contains(":") || value.contains("#") || value.contains("\"")
        guard needsQuoting else { return value }
        return "\"\(value.replacingOccurrences(of: "\"", with: "'"))\""
    }
}
