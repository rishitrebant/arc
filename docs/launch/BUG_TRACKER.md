# ARC — Bug Tracker

Bugs found during launch preparation. Excludes security issues (see SECURITY_AUDIT.md).

## Open

### BUG-001: Privacy policy inaccuracy (P0) — FIXED
**File:** `LEGAL/PRIVACY_POLICY.md`
**Description:** Claimed "I run no servers" and "do not collect personal data." The licensing server receives license keys, machine IDs, device names, and IP addresses.
**Fix:** Rewrote the short version, added a "Licence activation" section describing exact data flows, updated "What leaves your Mac" and "Your rights" sections.
**Status:** Fixed (2026-12-13). Still marked as draft — requires qualified legal review before publication.

### BUG-002: DMG readme includes Gatekeeper bypass instructions (P0)
**File:** `scripts/make-dmg.sh` (lines 84-101, the heredoc)
**Description:** Tells users to run `xattr -dr com.apple.quarantine` — unacceptable for a commercial product. Must be removed once the app is properly signed and notarized.
**Fix:** Remove the quarantine instruction. Replace with standard "drag to Applications" only.
**Status:** Identified — fix deferred until Developer ID is obtained

### BUG-003: Placeholder URLs and emails in License.swift (P0)
**File:** `Island/Core/Utilities/Tools/License.swift` lines 16-19
**Description:** `YOUR-SUBDOMAIN`, `YOUR-STORE`, `YOUR-DOMAIN` placeholders. App would crash or fail silently if enforcement were enabled.
**Fix:** Centralize configuration; fill when infrastructure is ready.
**Status:** Identified

### BUG-004: Placeholder contact email in privacy policy (P1)
**File:** `LEGAL/PRIVACY_POLICY.md` line 57
**Description:** `[YOUR CONTACT EMAIL]` placeholder.
**Fix:** Replace when contact email is decided.
**Status:** Identified — blocked on owner decision

## Closed

(None yet)
