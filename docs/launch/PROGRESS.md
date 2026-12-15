# ARC — Progress Log

## 2026-12-13 — Session 1

### Completed

- **Phase 0: Workspace setup**
  - Verified clean git state on `main` branch
  - Confirmed `server/secrets/` is gitignored and never committed to history
  - Private license-signing key exists locally but was never pushed
  - Created `docs/launch/` workspace with all required files
  - Mapped full project structure: 85+ Swift files, 16 activities, 1 vendor framework

- **Phase 0: Initial credential scan**
  - `server/secrets/license-signing-private.key` — local only, gitignored
  - `server/secrets/license-signing-public.key` — local only, gitignored
  - Sparkle EdDSA public key in `Config/Info-Extra.plist` — public key, safe
  - License public key in `License.swift` — public key, safe
  - No secrets found in git history for `server/secrets/`
  - Wrangler secrets configured via `wrangler secret put`, not in files

- **Phase 1: Initial architecture audit**
  - Identified all 16 activities and their source files
  - Mapped core architecture: ActivityEngine, WindowManager, Configuration
  - Identified MediaRemote vendor framework (private API — universal binary)
  - Reviewed licensing client (License.swift) and server (worker.js)
  - Reviewed Sparkle integration (UpdateController.swift)
  - Reviewed cleaning mode (event tap with proper countdown and emergency exit)
  - Reviewed AppleScript runner
  - Reviewed entitlements, DMG build script, Info-Extra.plist
  - Identified privacy policy inaccuracy (P0)

- **Phase 6: Security fixes implemented**
  - Fixed path traversal in `ShelfFileStore.persist` (FileDropModels.swift) — strips `/` from suggested filenames
  - Verified all 5 AppleScript call sites — no injection risk (hardcoded app names or properly escaped paths)
  - Verified clipboard history — memory-only, skips concealed/transient items, respects user toggle
  - Verified camera lifecycle — `stop()` properly invalidates poller and stops session, no recording
  - Verified cleaning mode — proper countdown, emergency exit, graceful permission denial

- **Phase 7: Licensing server hardening (worker.js)**
  - Added request body size limit (4KB max)
  - Added input type validation and length limits on all fields
  - Added download path sanitization (strips path traversal characters from R2 key)
  - Removed raw license key storage from KV (was `key:${fingerprint}` → raw key; now removed)
  - `/validate` now re-issues tokens from signed claims instead of re-checking provider (trade-off: revocation relies on 10-day token expiry until webhooks are added)

- **BUG-001 fix: Privacy policy rewritten**
  - Removed false "no servers" claim
  - Added "Licence activation" section describing exact server data flows
  - Updated "What leaves your Mac" to include licence activation
  - Updated "Your rights" to describe server-side data and deletion process
  - Still a draft — requires qualified legal review

- **Baseline build**
  - Debug build succeeds (Xcode, scheme Island, macOS destination)
  - One pre-existing Swift 6 concurrency warning in NoteActivity.swift
  - App signed with local "ARC Signing" identity

### In progress

- Remaining security audit items (ScreenSaverBridge, BrightnessControl, ScreenCapture, PasteMonitor)
- Full feature-by-feature manual verification
- Market research (Phase 2)
- Trademark research (Phase 3)

### Blocked

- Apple Developer ID enrollment (requires owner action + $99/yr)
- Notarization (requires Developer ID)
- Live payment integration (requires provider selection + KYC)
- Contact email (placeholder in legal docs)
