# OpenOats

[![Auto-Maintainer](https://am.whhite.com/badge/yazinsai/openoats)](https://am.whhite.com)

Local-first meeting transcription for Obsidian.

<p align="center">
  <a href="https://github.com/conmeara/OpenOats">
    <img src="https://img.shields.io/badge/Build_for-Mac-black?style=for-the-badge&logo=apple&logoColor=white" alt="Build for Mac" />
  </a>
</p>

This fork turns OpenOats into a capture tool first: record or import a meeting, transcribe locally, export Markdown into an Obsidian inbox, and optionally hand that Markdown file to a local agent such as Codex or Claude for summaries and filing.

<p align="center">
  <img src="assets/hero.svg" width="720" alt="OpenOats during a call — suggestions drawn from your own notes appear at the top, live transcript below" />
</p>

## Features

- **Works immediately without Ollama** — transcription is usable before any LLM, API key, or embedding provider is configured.
- **Local transcription first** — speech recognition runs on your Mac; audio is not sent to an LLM provider.
- **Obsidian-native exports** — sessions mirror to Markdown with frontmatter and timestamped transcript sections.
- **Vault inbox workflow** — point the notes folder at `00 Inbox` or any other PARA inbox destination.
- **Optional local post-export hook** — run a local shell command after Markdown export, with the exported file path passed in environment variables.
- **AI stays optional** — OpenRouter, Voyage AI, Ollama, Sidecast, and live suggestions remain opt-in systems for later phases.

## How it works

1. You start a call and hit **Live**
2. OpenOats transcribes both speakers locally on your Mac
3. The transcript is written to a Markdown meeting note
4. The note is mirrored into your Obsidian inbox
5. If enabled, a local command runs against the exported Markdown file so an agent can summarize, file, or link it

## Recording Consent & Legal Disclaimer

**Important:** OpenOats records and transcribes audio from your microphone and system audio. Many jurisdictions have laws requiring consent from some or all participants before a conversation may be recorded (e.g., two-party/all-party consent states in the U.S., GDPR in the EU).

**By using this software, you acknowledge and agree that:**

- **You are solely responsible** for determining whether recording is lawful in your jurisdiction and for obtaining any required consent from all participants before starting a session.
- **The developers and contributors of OpenOats provide no legal advice** and make no representations about the legality of recording in any jurisdiction.
- **The developers accept no liability** for any unauthorized or unlawful recording conducted using this software.

**Do not use this software to record conversations without proper consent where required by law.**

The app will ask you to acknowledge these obligations before your first recording session.

## Download

This fork is source-first while the product direction changes. Build locally:

```bash
./scripts/build_swift_app.sh
```

## Quick start

1. Open the DMG and drag OpenOats to Applications
2. Launch the app and grant microphone + system audio recording permissions
3. Open Settings (`Cmd+,`) and set **Obsidian Inbox** to your vault inbox, for example `00 Inbox`
4. Click **Idle** to go live, or import an existing recording from the Notes Workspace
5. Optional: enable **Local Export Hook** and point it at Codex, Claude, or a script

The first run downloads the local speech model (~600 MB).

## What you need

- Apple Silicon Mac, macOS 15+
- Xcode 26 / Swift 6.2
- No LLM is required for transcription and Markdown export
- Optional: Codex, Claude, or another local command for post-export summaries
- Optional: Ollama or cloud API keys for later AI features

## Local export hook

When the hook is enabled, OpenOats runs one local command after a Markdown export succeeds. The command receives:

- `OPENOATS_MARKDOWN_PATH`
- `OPENOATS_SESSION_ID`
- `OPENOATS_EXPORT_DIR`
- `OPENOATS_PACKAGE_DIR`
- `OPENOATS_MEETING_TITLE`
- `OPENOATS_STARTED_AT`
- `OPENOATS_HOOK_RUN_ID`

The hook is disabled by default. Failures are logged in diagnostics and surfaced in the app so they can be fixed and rerun.

## Privacy

- Speech is transcribed locally — audio never leaves your Mac
- AI providers are optional and disabled for the default capture-first path
- Local export hooks run on your machine and receive the exported Markdown path
- API keys are stored in your Mac's Keychain
- The app window is hidden from screen sharing by default
- Transcripts are saved locally to your configured Obsidian inbox or fallback notes folder

### Cloud mode: what data leaves your Mac

When using cloud providers, OpenOats makes the following network requests. **No audio is ever sent** — only text. In fully-local mode (Ollama for both LLM and embeddings), nothing touches the network at all.

#### 1. Knowledge base indexing — Voyage AI (`api.voyageai.com/v1/embeddings`)

**When:** Each time you index your knowledge base folder (on launch or when files change).

**What is sent:**
- Text chunks from your `.md` / `.txt` knowledge base files (split by markdown headings, 80–500 words each, with the header breadcrumb prepended)
- Model name (`voyage-4-lite`) and requested output dimensions (`256`)
- Input type (`document`)

Chunks are sent in batches of 32. Only new or changed files are embedded — unchanged files use a local cache.

#### 2. Knowledge base search — Voyage AI (`api.voyageai.com/v1/embeddings`)

**When:** Each time the suggestion pipeline runs (triggered by a substantive utterance from the other speaker, subject to a 90-second cooldown).

**What is sent:**
- 1–4 short query strings derived from the conversation: the latest utterance text, the current conversation topic, a short conversation summary, and the top open question
- Model name, dimensions, and input type (`query`)

#### 3. Knowledge base reranking — Voyage AI (`api.voyageai.com/v1/rerank`)

**When:** Immediately after step 2, if Voyage AI is the embedding provider.

**What is sent:**
- The primary search query (the latest utterance text)
- Up to 10 candidate KB chunk texts (from your own notes) for reranking
- Model name (`rerank-2.5-lite`)

#### 4. Conversation state update — OpenRouter (`openrouter.ai/api/v1/chat/completions`)

**When:** Periodically during a session when the conversation state needs refreshing.

**What is sent (as an LLM prompt):**
- The previous conversation state (topic, summary, open questions, tensions, recent decisions, goals — all derived from earlier LLM calls)
- Recent transcript utterances (both speakers, text only — labeled "You" / "Them")
- The latest utterance from the other speaker
- A system prompt instructing the model to update the conversation state

#### 5. Surfacing gate — OpenRouter (`openrouter.ai/api/v1/chat/completions`)

**When:** After the KB search returns relevant results, to decide whether a suggestion is worth showing.

**What is sent (as an LLM prompt):**
- The latest utterance from the other speaker
- Recent transcript exchange (both speakers, text only)
- Current conversation state (topic, summary, open questions, tensions)
- The detected trigger type and excerpt
- Up to 5 KB evidence chunks (text from your notes, with source file and header, plus relevance scores)
- Recently shown suggestion angles (short strings, to avoid repeats)

#### 6. Suggestion generation — OpenRouter (`openrouter.ai/api/v1/chat/completions`)

**When:** Only if the surfacing gate approves (all quality scores above threshold).

**What is sent (as an LLM prompt):**
- The latest utterance from the other speaker
- Current conversation state (topic and summary)
- The gate's reasoning string
- Up to 3 KB evidence chunks (text from your notes, with source file and header)

#### 7. Meeting notes generation — OpenRouter (`openrouter.ai/api/v1/chat/completions`)

**When:** When you click "Generate Notes" after a session.

**What is sent (as an LLM prompt):**
- The full session transcript (both speakers, with timestamps, labeled "You" / "Them") — truncated to ~60,000 characters if very long
- The meeting template's system prompt (e.g., instructions for formatting notes)

#### What is never sent

- **Audio** — transcription is always on-device via Apple Speech
- **File paths or filenames from your system** (only KB source filenames appear in prompts)
- **Your API keys to anyone other than the respective provider** (OpenRouter key to OpenRouter, Voyage key to Voyage)
- **Any data when using Ollama** — all requests go to your local machine

## Build

```bash
# Full build → sign → install to /Applications
./scripts/build_swift_app.sh

# Dev build only
cd OpenOats && swift build -c debug

# Package DMG
./scripts/make_dmg.sh
```

Optional env vars for code signing and notarization: `CODESIGN_IDENTITY`, `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD`.

## Repo layout

```
OpenOats/             SwiftUI app (Swift Package)
scripts/              Build, sign, and package scripts
assets/               Screenshot and app icon source
```

## License

MIT
