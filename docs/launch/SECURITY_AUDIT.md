# ARC — Security Audit

**Last updated:** 2026-12-13
**Status:** Initial findings — deep audit in progress

## Credential exposure

| Item | Location | In git? | Risk |
|------|----------|---------|------|
| License signing private key | `server/secrets/license-signing-private.key` | No (gitignored) | LOW — local only. If shared via archive, treat as compromised and rotate. |
| License signing public key | `server/secrets/license-signing-public.key` | No (gitignored) | None — public key |
| Sparkle EdDSA public key | `Config/Info-Extra.plist` | Yes | None — public key |
| License verification public key | `Island/Core/Utilities/Tools/License.swift` | Yes | None — public key |
| Wrangler secrets | Via `wrangler secret put` | No | OK — proper secret management |

**Action needed:** Prepare key rotation procedure. If the private key was ever shared in a zip/archive, rotate before enabling enforcement.

## Privacy policy inconsistency (P0)

The privacy policy (`LEGAL/PRIVACY_POLICY.md`) states:
> "I run no servers for it, and I do not collect, receive, sell or share your personal data."

**Reality:** The licensing server (`server/worker.js`) receives and stores:
- License keys (hashed to fingerprints in KV)
- Machine IDs (SHA-256 of IOPlatformUUID)
- Device names (`Host.current().localizedName` — real PII)
- IP addresses (inherent to any HTTP request)

**Fix:** Rewrite privacy policy to accurately describe the licensing data flow. Minimize device name collection (truncate or hash).

## Licensing server (`server/worker.js`)

### Non-atomic seat allocation (P1 — accepted risk)
KV get-modify-put is not atomic. Two simultaneous activations could both see 1/2 seats and both succeed (3 seats). Accepted because: 2-seat limit, low concurrency expected, worst case is a temporary extra seat. If this becomes a problem, migrate to Durable Objects.

### Raw license key stored in KV (P1 — FIXED)
Previously `key:${fingerprint}` stored the raw key. If KV were compromised, all keys were exposed.
**Fix:** Removed raw key storage. `/validate` now re-issues tokens using the signed claims from the existing token (which we signed at activation). Trade-off: subscription status can't be re-checked with the provider until webhooks are added. Revocation relies on 10-day token expiry. (2026-12-13)

### Device name handling (P1 — FIXED)
Device name is now trimmed and truncated to 60 chars at the server. The client still sends `Host.current().localizedName` — a future improvement could hash this or send only the model name.

### Rate limiting (P1 — documented, not yet deployed)
No rate limiting on the Worker. Add Cloudflare rate limiting rules before going live. Free tier supports basic rules.

### Request size limit (P2 — FIXED)
Added `Content-Length` check, reject > 4KB. (2026-12-13)

### Input validation (P2 — FIXED)
All POST body fields now type-checked (`typeof === "string"`), trimmed, and length-limited (key: 512, machine: 128, device: 60). (2026-12-13)

### Download path sanitization (P2 — FIXED)
`/download/<file>` now strips all characters except `[a-zA-Z0-9._-]`, preventing path traversal in R2 key lookups. (2026-12-13)

### License key in URL for `arc://activate?key=...` (P2 — accepted)
URL scheme passes the license key as a query parameter. URLs can appear in logs and browser history. Acceptable for launch — the key is used once to get a token, then isn't needed again.

## Application security

### AppleScript runner (`AppleScriptRunner.swift`)
Uses `/usr/bin/osascript -e <script>`. Script strings appear to be hardcoded throughout the codebase (Music, Spotify, YouTube control). **Need to verify no user input ever reaches these strings.** If user-controlled data (like a track title) were interpolated into a script, it would be a command injection vulnerability.

**Status:** Grep needed for all call sites.

### Clipboard history (`ClipboardHistory.swift`)
- In-memory only, not persisted to disk
- Skips items marked as concealed (password manager support)
- Cleared on quit

**Status:** Good design. Verify the concealed-item check.

### Cleaning mode (`CleaningActivity.swift`)
- 3-second countdown before locking
- Explicit "Unlock" / "Cancel" button always visible
- Auto-unlocks after 90 seconds
- Fails gracefully if Accessibility permission denied

**Status:** Safe. The emergency exit always works.

### Camera (`CameraPreview.swift`)
**Need to verify:** Camera session stops reliably when the camera page closes or ARC quits.

### Screen capture (`ScreenCapture.swift`)
**Need to verify:** No persistent storage of captures. OCR runs locally via Vision framework.

### File handling (`FileDrop/`)
**Need to verify:** Temporary files are cleaned up. No path traversal in file operations. Archive extraction is safe against zip bombs and symlink attacks.

### Keychain usage (`License.swift`)
- Uses `kSecAttrAccessibleAfterFirstUnlock` — data available after first unlock, survives reboots
- Service name `com.island.app.license` — will need updating with new bundle ID
- Stores trial start date and license token

**Status:** Reasonable for licensing data.

## Entitlements (`scripts/ARC.entitlements`)

| Entitlement | Justified? |
|-------------|-----------|
| `com.apple.security.automation.apple-events` | Yes — Music, Spotify, browser control |
| `com.apple.security.device.camera` | Yes — camera preview feature |
| `com.apple.security.device.bluetooth` | Yes — audio device detection |
| `com.apple.security.personal-information.calendars` | Yes — calendar activity |

**Missing from entitlements but used in code:**
- Accessibility (event tap for cleaning mode) — granted via System Settings, not entitlement
- Input Monitoring (paste monitor) — granted via System Settings
- Screen Recording (privacy monitor, screen capture) — granted via System Settings
- Downloads folder access — granted via sandbox exception or user consent

## File handling — path traversal (P2, FIXED)

`ShelfFileStore.persist` appended a drag's `suggestedName` to the temp directory without stripping path separators. A crafted drag with `../` in the name could write outside the shelf directory.

**Fix applied:** Strip path components, keeping only the last segment of `suggestedName`. (2026-12-13)

## Completed audit items

- [x] AppleScript injection — **SAFE.** All 5 call sites use hardcoded app names or properly escaped file paths (OfficeConverter.escape handles `"` and `\`).
- [x] Camera session lifecycle — **SAFE.** CameraController.stop() invalidates the poller timer and stops the AVCaptureSession. Nothing is recorded or saved.
- [x] Clipboard concealed-item filtering — **SAFE.** Skips `ConcealedType`, `TransientType`, `AutoGeneratedType` (1Password, Bitwarden, Keychain convention). Memory-only, 30 entries max, respects user toggle.
- [x] File drop path safety — **FIXED.** See above.
- [x] Force unwraps — **ACCEPTABLE.** AppDelegate uses `!` for activity properties (standard Cocoa pattern, all initialized in `applicationDidFinishLaunching`). One safe force unwrap in YouTubeService inside a nil check. No unsafe force unwraps found.
- [x] Baseline build — **PASSES.** Debug build succeeds with one pre-existing Swift 6 concurrency warning in NoteActivity.swift.

## Remaining audit items

- [ ] Audit ScreenSaverBridge for privilege concerns
- [ ] Review all network calls beyond licensing
- [ ] Assess URL scheme handler (`arc://activate?key=...`) for malicious input
- [ ] Verify FileConverter/FileCompressor temp file cleanup
- [ ] Check BrightnessControl for private API usage
- [ ] Audit ScreenCapture for data handling
- [ ] Review PasteMonitor (Input Monitoring) scope
