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
