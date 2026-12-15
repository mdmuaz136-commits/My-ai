# Changelog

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
