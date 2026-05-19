# OpenOats Local-First Fork Direction

## Product Goal

Turn meeting recordings into useful Markdown notes in Conor's Obsidian PARA system, with optional local or CLI-agent assistance for summarizing, filing, and connecting each meeting to existing context.

OpenOats should feel like a capture tool first. A user should be able to record or import a meeting, transcribe it, write the transcript and notes into Obsidian, and optionally invoke Codex or Claude to add summaries and organization.

## Product Stance

- Repositories hold code.
- Obsidian holds durable work context.
- Audio transcription and Markdown export must work before any LLM setup.
- AI features are optional follow-up layers, not first-run blockers.
- Cloud features must stay explicit and opt-in.

## Phase 1 Scope

- Keep transcription and Markdown export as the primary workflow.
- Default live copilot and suggestion surfaces off for new users.
- Rename the primary notes destination around the Obsidian inbox workflow.
- Let users configure a local post-export command.
- Pass exported Markdown metadata through environment variables to avoid hard-coded agent assumptions.
- Log and surface hook failures so a user can fix the command and rerun the export.

## Intended Workflow

1. User opens the app without installing Ollama.
2. User sets the Obsidian inbox destination, such as `00 Inbox`.
3. User records or imports a meeting.
4. OpenOats transcribes locally.
5. OpenOats exports Markdown into the inbox.
6. Optional local hook runs against the exported Markdown file.
7. Codex, Claude, or a script can summarize at the top, file into PARA, or link related notes.

## Explicitly Deferred

- Refactoring the live meeting copilot.
- Live related-note surfacing during meetings.
- Cloud-provider UX cleanup beyond making those paths optional.
- A first-class agent orchestration UI.
- Automatic PARA filing decisions inside OpenOats itself.

## Success Criteria

- A new user can use OpenOats for transcription without configuring an LLM.
- Conor can point OpenOats at the Notes vault and `00 Inbox`, then see clean Markdown exports appear there.
- Optional agent hooks can summarize and organize meeting notes without rerunning recursively.
- Hook failures are visible and recoverable.
- The app preserves local-first trust: no surprise cloud dependency, no hidden external processing, no unclear file writes.
