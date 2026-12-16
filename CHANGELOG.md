# Changelog

## 0.7.4+13 — Linux Sandbox Symlink/Hardlink Extraction Fix

### Fixed
- **`proot error: execve("/bin/sh"): Exec format error` root-caused**: Alpine minirootfs relies on symlinks (`/bin/sh -> busybox`, `/lib/ld-musl-aarch64.so.1`) and hardlinks, which the previous `if (file.isFile)` tar loop wrote as empty files — the extractor now runs in two phases: regular files first, then real symlinks via `Link.createSync` (with copy fallback), hardlinks resolved by copying their target, and true empty files preserved
- **Setup self-heals**: existing broken rootfs (symlinks stored as empty files from a previous failed setup) is detected via `verifyRootfs` (`/bin/busybox` + `/bin/sh` present and non-empty) and automatically wiped + re-extracted
- **proot environment hardened**: `PROOT_TMP_DIR` now points to a pre-created writable `tmp/` inside the app sandbox dir, and `PROOT_NO_SECCOMP=1` is set so proot never fails on Android's read-only `/tmp` or seccomp filters
- **DNS written on every setup**: `etc/resolv.conf` (`nameserver 8.8.8.8` + `1.1.1.1`) is refreshed even when the rootfs was already extracted, so `apk update && apk add` always has working DNS
- Clear error message if the re-extracted rootfs still fails verification (storage hint)

### Tests
- New sandbox tests: synthetic alpine-style tar (dir + busybox + `/bin/sh` symlink + empty file) extracts as a real symlink; DNS config; rootfs verification edge cases

## 0.7.3+12 — Dynamic Gemini Image Model Resolution

### Fixed
- **image_generate tool**: removed the last hardcoded model ID — the Gemini image model is now discovered dynamically from `/v1beta/models` (image-capable, `generateContent`/`predict` enabled) and cached; if Google deprecates `gemini-2.5-flash-image`, the newest available image model is picked automatically (fallback ID kept for offline resolution failures)

## 0.7.2+11 — Future-Proof Provider & Model Architecture

### Changed
- **Zero hardcoded model names**: `testConnection` now verifies credentials via `GET /models` only (Gemini `/v1beta/models?key=`, Anthropic `/v1/models` with `x-api-key` + `anthropic-version`, OpenAI-compatible `/models` with Bearer) — no risky chat ping that fails on free-tier 429 / balance 402 / terms 400
- **`GET /models` 200 → URL + key verified**: provider saved immediately, all fetched chat models stored, smart default model auto-picked and set globally
- **Custom-proxy `/models` 404 handling**: provider still saves with a manual model ID instead of blocking (`ModelsEndpointUnavailable`)

### Added
- **Fully dynamic model scoring** (`pickBestChatModel`): tiered family/flash/pro scoring with version tiebreak — future models like `gemini-3.5-flash` are auto-picked; no static model lists anywhere
- **Universal non-chat exclusion** extended: `orpheus`, `robotics`, `computer-use`, `preview-image` added to the dynamic deny regex
- **Provider tap → live models bottom sheet** (`provider_models_sheet.dart`): tapping any provider shows its live fetched chat models; one tap switches the default model anytime (cached list shows instantly, then live refresh)
- **In-chat "Switch Model" button**: model errors (404 / 400 / 429 / quota / deprecated) render a one-tap button that opens the current provider's models sheet
- **Auto-fallback widened**: 404 / 400 / quota / deprecated errors now trigger retry on the next healthy model candidate

### Fixed
- Base URL normalization: trailing-slash strip, duplicate-slash collapse, `/v1/v1` collapse; OpenAI-compatible base auto-appends `/v1`

## 0.7.1+10 — Blueprint Parity: Research Export, Token/Cost Usage, Project-Grouped History

### Added
- **Research report export**: completed deep-research cards now show "Export PDF" and "Export Markdown" buttons; reports are saved to `Documents/SeekHunter/exports/` (shared shared PDF writer with bundled NotoSansBengali so Bengali reports render correctly) with one-tap Share
- **Token & cost usage panel** (Settings): total tokens in/out, estimated cost, request count, and top-5 models by token consumption — surfaced from the UsageLogs table that was previously write-only
- **Project-grouped chat history** (Drawer): chats belonging to a project now appear under the project's name header; everything else stays under "Recent" (pure, unit-tested grouping)

### Fixed
- `file_generate`'s styled-PDF writer extracted into a shared `writeStyledPdf` helper (reused by research export)

## 0.7.0+9 — Pro Chart Engine (Dual-Engine) + Natural Read-Aloud Player (Milestone C)

### Added
- **`chart_generate` tool — dual-engine data/chart generator**: `bar`, `grouped_bar`, `line`, `area`, `pie`, `donut`, `scatter` charts from `labels` + named `series`
  - Engine 1: Python `matplotlib` inside the built-in proot Linux sandbox (publication-grade 220 DPI PNG, clean typography, external legends, light/dark theme matching, optional data labels)
  - Engine 2: zero-dependency Flutter `CustomPainter` → `PictureRecorder` → PNG renderer — instant charts even offline or before the sandbox is installed; automatic fallback between engines
  - Input validation with human-readable errors (type check, label/value count match, pie/donut single-series, grouped_bar 2+ series, NaN/Infinity rejection)
- **Interactive chart card in chat**: full-screen pinch-to-zoom viewer, Save to Gallery (`Pictures/SeekHunter`), Share, and an expandable "View Data Table" toggle
- **Natural Read-Aloud (Tool 6)**: 🔊 Listen action on every AI answer
  - Smart markdown-to-speech pre-processor: strips headings/bold/links/URLs/tables, replaces code blocks with "Code block skipped."
  - Auto language switching (`bn-BD` / `en-US`) per sentence via Bengali Unicode detection — Android `TextToSpeech` voice switches seamlessly mid-answer
  - Floating mini-player bar: Play/Pause/Stop, speed cycling (0.75x / 1.0x / 1.25x / 1.5x), and sentence-level progress ("Sentence 3 of 24"); resume continues from the current sentence
- **SOUL update**: agent guidance for `chart_generate`, browser tools and read-aloud-friendly answer structure

### Fixed
- Chart tool registry registered in both chat and scheduled background runs

## 0.6.0+8 — In-App WebView Browser Agent + Smart Tiered Memory

### Added
- **In-app WebView browser agent** (`browser_open` / `browser_inspect` / `browser_act`): loads URLs in a headless in-app WebView, returns page title/final URL/clean readable text plus a numbered index of visible interactive elements with labels, hrefs and tap coordinates; actions: `click`, `type`, `scroll`, `go_back` with post-action re-inspection
- **"View / Take Over" browser takeover**: when the agent needs approval for `browser_act` (clicking/typing), the permission sheet offers a live in-app browser sheet so manual login/CAPTCHA is possible, then control hands back to the agent
- **Smart ranked & tiered memory** (DB schema v2): every memory now stores `title`, `category` (profile/preference/project/topic), `l0_index` (1-line), `l1_overview` (2-3 line gist), `l2_content` (full markdown), `importance` (1-5), `access_count`, `created_at`, `updated_at`; old v1 memories are migrated automatically and legacy markdown files are imported
- **Hybrid memory ranking**: relevance (token overlap, Bengali + English) + importance + recency decay (30-day half-life style) + access frequency decide what enters the prompt; only the compact L0 index plus L1 overviews of the top matches are injected (token saver), and the agent loads full L2 via `memory_read` (by id or query) on demand
- **Memory deduplication**: `<memory_save>` and `memory_write` merge into an existing memory (Jaccard title/L0 similarity) instead of creating duplicates; importance keeps the max
- **Memory UI in Library**: category badges, 5-star importance, access count and last-used time per memory; tap to read full L2 content
- **Markdown sync**: every memory is mirrored to a human-readable `memory-<id>.md` file

### Fixed
- `memory_read` no longer calls retrieval twice; `memory_write` schema updated to the tiered fields (`title`/`summary`/`content`/`category`/`importance`)

## 0.5.0+7 — Personal Phone Assistant, File Generation, Universal Provider Fix, Banglish Voice Fix

### Added
- **Real runtime phone permissions**: one-tap Android system popups for `CALL_PHONE`, `READ_CONTACTS`, `SEND_SMS`, `READ_SMS`, `READ_CALENDAR`, `WRITE_CALENDAR`, `RECORD_AUDIO`, `POST_NOTIFICATIONS` via `NativeBridge` (`permissions_status` / `request_permissions`), with a shared live "Phone Assistant Permissions" panel in Onboarding and Settings plus shortcuts to Accessibility Service and Notification Listener settings
- **`contacts_search` tool**: resolves human names ("Call Abbu") to phone numbers via `ContactsContract` before calls/SMS confirmation
- **Screen automation upgrades**: `open_app` resolves human app names (WhatsApp, YouTube, Chrome...) via package label matching; `screen_read` returns structured nodes with tap coordinates and editable flags; reliable 450-550ms UI settle delays after tap/swipe/type
- **`file_generate` tool**: generates PDF (with Inter + NotoSansBengali fonts so Bengali renders correctly), Markdown, CSV, HTML, JSON and TXT files, with a "File Ready" card in chat (Open / Share)
- **Universal file reader**: `.docx` attachments now extract real text (`word/document.xml` via archive)
- **SOUL update**: Seek Hunter now acts as both a Coding Agent and a Personal Phone Assistant

### Fixed
- **Universal non-chat model exclusion**: default model auto-selection never picks image/tts/audio/embedding/guard models on any provider
- **Smart per-provider default model priority** (Gemini 2.5-flash, Groq llama-3.3-70b, Mistral small, DeepSeek chat, Anthropic sonnet, ...)
- **Crisp human-readable provider errors**: `401: Invalid API Key`, `429: Quota/Rate limit exceeded — try another model`, etc. instead of raw JSON walls (all Dio error paths, stream `ResponseBody` bodies read and decoded)
- **Banglish voice typing fixed**: বাংলা/English voice chip, Groq Whisper `language=bn` + Bengali-script-lock prompt, local fallback locked to `bn_BD`

## 0.4.2+6 — 5-Pass Audit: UI overflow fix, agent output cap, signing & CI resilience

### Fixed (Pass 1 — analysis)
- `BuildContext` used across async gaps without mounted guards in the voice flow (`chat_screen.dart`) and file editor (`files_screen.dart`) — potential crashes after async operations
- Removed unused `dart:ui` import, dead string interpolations, and minor lint issues across 6 files (68 → 58 infos; the rest are framework deprecation notices from the pinned Flutter fork)

### Fixed (Pass 3 — UI)
- Model • Autonomy pill in the top bar could overflow/clip on 360px screens with long model IDs (e.g. OpenRouter's `meta-llama/llama-3.3-70b-instruct`) — now width-capped with ellipsis

### Fixed (Pass 4 — agent loop)
- Global 12k-char cap on tool outputs in the agent loop — a tool returning a huge result (big file read, large web fetch) could blow up the model context; per-tool truncation remains, this is the backstop

### Fixed (Pass 5 — signing & CI)
- **APK signing is now persistent across releases**: each CI run previously generated a fresh random debug keystore, so a new APK could never install over the previous release without uninstalling (data loss). The signing key is now cached across builds (`actions/cache`), and `build.gradle.kts` supports optional `SEEKHUNTER_KEYSTORE_*` secrets for a permanent release key (PKCS12)
- **Build step retries up to 3 times** (60s apart) on transient Maven/Gradle network errors like the HTTP 429 that failed the previous CI run

## 0.4.1+5 — Fix "Instance of 'ResponseBody'" errors + /models-first connection test

### Fixed
- **CI build failure**: `record 5.2.1` pins `record_linux 0.7.2`, which no longer compiles against `record_platform_interface 1.6.0` (`hasPermission` signature change) — pinned `record_linux: 1.3.1` via `dependency_overrides` (same platform interface, fixed implementation)
- **"connection failed: Instance of 'ResponseBody'"** — when a streaming request fails with `ResponseType.stream`, `e.response.data` is a `ResponseBody` object whose `toString()` is useless; all three clients (Gemini, OpenAI-compatible, Anthropic) now read the real stream text (`utf8.decoder.bind(body.stream).join()`), parse the provider's actual JSON error message (Gemini `error.message`, OpenAI `error.message`, Anthropic `error.message`), and show it instead
- New shared helper `lib/data/providers/dio_error.dart` (`describeDioError`) with unit tests covering stream bodies, JSON maps, plain-text bodies, and non-HTTP failures

### Improved
- **Connection test now verifies `GET /models` first** (Gemini: `GET /v1beta/models?key=...`) before any chat ping, so it fails on the real cause (bad key / wrong URL) instead of a hardcoded or deprecated model name
- On `/models` success, the best active chat model is auto-selected (tool-capable, embedding/tts/image models excluded, newer stable versions like `gemini-2.5-flash` preferred, deprecated/preview demoted) and saved as the global default
- Model-fetch and stream errors are surfaced as friendly, human-readable provider messages in the Save & Test snackbar

## 0.4.0+4 — Groq Whisper Voice Input with Automatic Local Fallback

### Added
- Two-tier voice input: primary **Groq Whisper** (`whisper-large-v3-turbo`) — the Mic button records a clean `.m4a` via the `record` package (live pulse, cancel/stop button) and uploads it with a multipart POST to `https://api.groq.com/openai/v1/audio/transcriptions`; excellent for mixed Bengali + English
- Automatic silent fallback to the on-device **local `speech_to_text`** engine (`bn-BD` / `en-US`) when no Groq key is saved, the device is offline, or the Groq request fails/times out — no blocking error is shown
- Groq voice key is auto-detected from any `api.groq.com` provider already saved in the encrypted provider vault
- Tiny subtle voice badge above the input pill while listening: `Whisper` (Groq) or `Local` (on-device), plus a "Transcribing…" state while the audio is uploaded
- Transcribed text is inserted directly into the wide floating input bar so it can be edited before sending
- New `GroqWhisperClient` (`lib/data/voice/groq_whisper.dart`) with unit tests covering the endpoint/model contract, multipart request shape, HTTP-error fallback signal, malformed-JSON safety, and temp-file cleanup

## 0.3.0+3 — Claude UI, 2-Field Providers, Anthropic Support

### Added
- Anthropic native adapter (`anthropic_client.dart`): `x-api-key` + `anthropic-version` headers, SSE streaming, tool_use/tool_result blocks, base64 image blocks, system prompt as top-level field
- Auto-detect API format from Base URL: `generativelanguage.googleapis.com` → Gemini, `api.anthropic.com` → Anthropic, everything else → OpenAI-compatible
- Ultra-simple 2-field "Add Provider" dialog: quick-pick chips (Gemini, Claude/Anthropic, Mistral, DeepSeek, OpenRouter, Groq, Custom), only Base URL + API key visible; display name derived from domain, default model auto-fetched from `/models`, overrides collapsed under "Advanced (optional)"
- Claude Android-style UI: warm Light (Claude Day `#FAF9F5`) & Dark (Claude Night `#191918`) themes, one-tap theme toggle in the left drawer, minimal top bar with `Model • Autonomy ▾` pill and New Chat button
- Bottom icon-only workspace strip (Chat, Files, Library) — Terminal removed from the main UI; manual Terminal access moved to Left Drawer and Settings → Advanced while the proot sandbox still runs silently for agent tools and skill scripts
- Wide floating pill input bar (radius 28) — model chip moved to the top bar so the text field is never squeezed; `+` attach, mic, and circular Send/Stop
- Airy empty chat screen: emblem + serif greeting ("What should we hunt?" / "কী নিয়ে কাজ করবো?") + single status pill
- Strict automatic versioning: APK named `Seek-Hunter-vX.Y.Z.apk`, GitHub Release auto-created/updated with the APK on every push to `main` or `v*` tag

## 0.1.0+1 — M1 Foundation

### Added
- Dark minimal theme (`#0B0F19` background, `#6366F1`/`#8B5CF6` accents) + light theme option
- App shell: left slide-out drawer + top `Chat | Files | Terminal` tabs (no bottom navigation)
- Bengali (`bn`) / English (`en`) localization, switchable in-app, defaults to phone language
- Drift (SQLite) database: settings, projects, chats, messages, provider configs, tasks, usage logs, memories, skills
- Secure storage wrapper (Android Keystore backed) for future API keys
- App lock via fingerprint / device PIN (`local_auth`)
- 4-step onboarding: language → first provider → phone permissions → app lock
- Empty-state chat screen with suggestion chips and M1 input bar skeleton
- Settings screen with collapsed Advanced section
- GitHub Actions workflow building a release APK on every push to `main`
- Unit tests for the database and app boot flow

## 0.2.0+2 — M2–M10 Complete

### Added
- M2: multi-provider streaming (OpenAI-compatible + Gemini), model fetch, connection test
- M3: streaming chat UI with plan card and tool chips, copy/regenerate actions, text-file attachments, provider fallback with exponential backoff, context auto-summarization
- M4: Hermes agent loop (Plan→Act→Observe→Verify), SOUL prompt, permission gate with deny-list, 3-level autonomy
- M5: real Files editor, Terminal tab (system shell), git tool with PAT injection and output redaction, GitHub REST tool
- M6: markdown memory with keyword retrieval, SKILL.md skill loader (3 starter skills), Streamable HTTP MCP client, distillation tags
- M7: phone automation via AccessibilityService + NotificationListener (tap/swipe/type/read screen/notifications, app open, alarm, calendar, SMS, call — all ask-permission)
- M8: task scheduler (once/daily/weekly/custom) with WorkManager headless runs, local notifications, schedule_task tool, Tasks screen
- M9: on-device model manager (GGUF download with progress, pause/Range-resume, delete) + honest engine placeholder
- M10: secret redaction util, smart head+tail truncation, friendly bn/en error messages, editable SOUL prompt in Advanced settings

### Limitations (honest)
- On-device inference requires a native llama.cpp plugin (not bundled)
- Image/PDF attachment contents are not parsed (text files only)
- Voice input is a placeholder
- Terminal uses the limited Android /system/bin/sh
