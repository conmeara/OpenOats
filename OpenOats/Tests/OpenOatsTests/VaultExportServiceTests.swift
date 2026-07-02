import XCTest
@testable import OpenOatsKit

final class VaultExportServiceTests: XCTestCase {

    private func makeIndex(title: String?) -> SessionIndex {
        SessionIndex(
            id: "test-session",
            startedAt: Date(timeIntervalSince1970: 1_782_000_000), // 2026-06-21 UTC
            endedAt: Date(timeIntervalSince1970: 1_782_001_800),
            templateSnapshot: nil,
            title: title,
            utteranceCount: 2,
            hasNotes: false,
            language: "en-US",
            meetingApp: "Zoom",
            engine: "parakeet-v3",
            transcriptIssue: nil
        )
    }

    func testBuildMarkdownHasVaultFrontmatterAndTranscript() {
        let utterances = [
            Utterance(text: "raw text", speaker: .you, cleanedText: "Hello there"),
            Utterance(text: "General Kenobi", speaker: .them),
        ]
        let md = VaultExportService.buildMarkdown(
            sessionIndex: makeIndex(title: "Architecture sync"),
            utterances: utterances
        )

        XCTAssertTrue(md.hasPrefix("---\n"), "frontmatter fence must open the file")
        XCTAssertTrue(md.contains("type: Source"))
        XCTAssertTrue(md.contains("status: needs-review"))
        XCTAssertTrue(md.contains("meeting-app: Zoom"))
        XCTAssertTrue(md.contains("session-id: test-session"))
        XCTAssertTrue(md.contains("# Architecture sync"))
        XCTAssertTrue(md.contains("**You:** Hello there"), "cleaned text preferred over raw")
        XCTAssertTrue(md.contains("**Them:** General Kenobi"))
    }

    func testBuildMarkdownSkipsEmptyUtterancesAndDefaultsTitle() {
        let utterances = [
            Utterance(text: "   ", speaker: .you),
            Utterance(text: "only real line", speaker: .them),
        ]
        let md = VaultExportService.buildMarkdown(
            sessionIndex: makeIndex(title: "  "),
            utterances: utterances
        )

        XCTAssertTrue(md.contains("# Meeting"), "blank titles fall back to Meeting")
        XCTAssertFalse(md.contains("**You:**"), "whitespace-only utterances are dropped")
        XCTAssertTrue(md.contains("only real line"))
    }

    func testSanitizeFilenameStripsSeparatorsAndWikilinkChars() {
        XCTAssertEqual(
            VaultExportService.sanitizeFilename("a/b: c [d] #e"),
            "a-b- c -d- -e"
        )
        XCTAssertEqual(VaultExportService.sanitizeFilename("   "), "Meeting")
        XCTAssertLessThanOrEqual(
            VaultExportService.sanitizeFilename(String(repeating: "x", count: 200)).count,
            80
        )
    }

    func testLastMeaningfulLinePicksLastNonEmptyAndTruncates() {
        XCTAssertEqual(
            VaultHarnessRunner.lastMeaningfulLine(of: "first\n\n  done: 3 filed  \n\n"),
            "done: 3 filed"
        )
        let long = String(repeating: "y", count: 300)
        XCTAssertEqual(VaultHarnessRunner.lastMeaningfulLine(of: long).count, 161)
    }
}
