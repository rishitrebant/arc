# ARC — Master Plan

**Last updated:** 2026-12-13

## Phase priority order

Phases are not strictly sequential. Security fixes and legal corrections happen alongside research.

### Now (this session)

- [x] Phase 0: Workspace, git safety, credential scan
- [ ] Phase 1: Architecture and feature audit (started)
- [ ] Phase 6: Initial security findings and fixes
- [ ] Phase 7: Licensing server audit and hardening

### Next sessions

- Phase 2: Market research and positioning
- Phase 3: Naming and trademark research
- Phase 4: Legal and regulatory research
- Phase 5: Dependency and asset audit
- Phase 8: Payments and pricing research
- Phase 9: UI/UX polish pass
- Phase 10: Performance baselining
- Phase 11: Compatibility and private API audit
- Phase 12: Apple Developer ID setup guide
- Phase 13: Sparkle migration plan
- Phase 14: Testing strategy
- Phase 15: Infrastructure planning
- Phase 16: Website handoff document
- Phase 17: Marketing preparation
- Phase 18: Final audit
- Phase 19: Launch checklist finalization

## Implementation roadmap

### P0 — Launch blocking

1. Fix privacy policy to accurately describe licensing server data flows
2. Remove Gatekeeper bypass instructions from DMG readme
3. Fill or remove placeholder URLs/emails (or gate behind config)
4. Obtain Apple Developer ID (manual — owner action)
5. Notarize and sign for distribution (after Developer ID)
6. Harden licensing server (atomic seats, rate limiting, input validation)
7. Verify AppleScript injection safety
8. Product name trademark clearance

### P1 — Important before launch

1. Key rotation plan for signing credentials
2. Replace or audit Lemon Squeezy integration
3. Bundle ID migration plan
4. MediaRemote private API risk assessment and fallback
5. Sparkle feed migration from GitHub to production CDN
6. Complete legal document accuracy pass
7. Payment provider onboarding
8. Performance baseline and optimization
9. Accessibility audit (VoiceOver, Reduce Motion)

### P2 — Desirable improvements

1. UI polish pass on all 16 activities
2. Onboarding flow for permissions
3. Settings reorganization
4. License recovery UX
5. Device management UX
6. Error states and empty states refinement

### P3 — Future enhancements

1. Volume/brightness HUD
2. Calls activity
3. Per-activity settings
4. API for third-party Live Activities
