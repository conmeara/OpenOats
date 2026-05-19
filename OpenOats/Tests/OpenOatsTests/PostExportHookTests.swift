import XCTest
@testable import OpenOatsKit

final class PostExportHookTests: XCTestCase {
    func testRunnerPassesExportEnvironment() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("PostExportHookTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let markdownURL = root.appendingPathComponent("meeting.md")
        try "# Meeting\n".write(to: markdownURL, atomically: true, encoding: .utf8)
        let logURL = root.appendingPathComponent("hook.log")
        let command = "printf '%s|%s|%s' \"$OPENOATS_SESSION_ID\" \"$OPENOATS_MARKDOWN_PATH\" \"$OPENOATS_HOOK_EVENT\" > \"\(logURL.path)\""

        let result = PostExportHookRunner.run(
            config: PostExportHookConfig(isEnabled: true, command: command, timeoutSeconds: 5),
            context: PostExportHookContext(
                sessionID: "session-test",
                title: "Test Meeting",
                startedAt: Date(timeIntervalSince1970: 0),
                markdownFileURL: markdownURL,
                packageDirectoryURL: nil,
                outputDirectoryURL: root
            )
        )

        XCTAssertEqual(result?.succeeded, true)
        let log = try String(contentsOf: logURL, encoding: .utf8)
        XCTAssertEqual(log, "session-test|\(markdownURL.path)|markdown_exported")
    }

    func testRunnerReportsCommandFailure() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("PostExportHookTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let markdownURL = root.appendingPathComponent("meeting.md")
        try "# Meeting\n".write(to: markdownURL, atomically: true, encoding: .utf8)

        let result = PostExportHookRunner.run(
            config: PostExportHookConfig(isEnabled: true, command: "printf 'nope' >&2; exit 7", timeoutSeconds: 5),
            context: PostExportHookContext(
                sessionID: "session-test",
                title: nil,
                startedAt: Date(timeIntervalSince1970: 0),
                markdownFileURL: markdownURL,
                packageDirectoryURL: nil,
                outputDirectoryURL: root
            )
        )

        XCTAssertEqual(result?.succeeded, false)
        XCTAssertEqual(result?.exitCode, 7)
        XCTAssertEqual(result?.stderr, "nope")
        XCTAssertEqual(result?.userFacingFailure, "Post-export hook exited with status 7: nope")
    }
}
