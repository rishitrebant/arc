# ARC — Launch Control Center

**Last updated:** 2026-12-13
**Phase:** 0 — Workspace established, initial audit in progress

## Executive summary

ARC is a native macOS notch activity system (Swift/SwiftUI/AppKit) with 16 activities, a Cloudflare Worker licensing backend, Sparkle updater, and a screen saver. The codebase is well-structured and substantial (~85 Swift files). License enforcement is intentionally disabled pre-launch. No Apple Developer ID yet.

## Application readiness

| Area | Status |
|------|--------|
| Core app functionality | Appears functional (needs manual verification) |
| Licensing client | Implemented, enforcement off |
| Licensing server | Implemented, placeholder URLs |
| Sparkle updates | Configured, points to GitHub |
| Code signing | Self-signed identity only |
| Notarization | Blocked — no Developer ID |
| Security audit | In progress |
| Legal documents | Drafted, contain inaccuracies |
| Tests | Need assessment |
| Performance | Not baselined |

## Critical issues found (P0)

1. **Privacy policy claims "no servers"** — but licensing Worker processes license keys, machine IDs, and device names. Must be corrected before any public release.
2. **DMG readme tells users to bypass Gatekeeper** (`xattr -dr com.apple.quarantine`). Must be removed for commercial release.
3. **Placeholder URLs and emails** throughout License.swift and legal docs.
4. **No Apple Developer ID** — cannot notarize or distribute commercially.

## Important issues (P1)

1. **Private signing key in local directory** — gitignored and never committed, but if shared in archives, treat as compromised. Key rotation plan needed.
2. **Non-atomic seat allocation** in Worker (KV get-modify-put race).
3. **Device name sent to server** (PII — `Host.current().localizedName`).
4. **Lemon Squeezy integration** — verify current provider status.
5. **MediaRemote private framework** — distribution and Apple review risk.
6. **Bundle ID `com.island.app`** — too generic for commercial product.
7. **URL scheme `arc://`** — name conflict risk.
8. **AppleScript runner** — verify no user input reaches script strings.
9. **Sparkle feed on public GitHub** — needs migration plan.

## Remaining decisions requiring approval

- [ ] Product name (trademark research needed)
- [ ] Business structure (individual vs. LLP/company)
- [ ] Payment provider selection
- [ ] Final pricing
- [ ] Apple Developer enrollment
- [ ] Key rotation timing
- [ ] Distribution model (public DMG + license enforcement vs. gated downloads)

## Next priorities

1. Complete security audit (Phase 6 — in progress)
2. Attempt baseline Xcode build
3. Full feature inventory verification
4. Begin market and trademark research
5. Fix privacy policy inaccuracies
6. Harden licensing server
