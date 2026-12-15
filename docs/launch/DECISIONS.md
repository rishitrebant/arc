# ARC — Decisions Log

Tracks decisions made or pending. Each entry records the choice, rationale, and date.

## Pending

### Product name
**Options:** Keep "ARC" (with trademark research), or rebrand.
**Status:** Research not started. Needed before: brand assets, bundle ID, domain, marketing.
**Blocker level:** P0 for launch.

### Business structure
**Options:** Individual/sole proprietor, LLP, Pvt Ltd.
**Status:** Research not started.
**Blocker level:** P1 — needed for payment provider onboarding and tax registration.

### Payment provider
**Options:** Razorpay (India), Paddle/Polar (international MoR), dual setup.
**Status:** Research not started. Lemon Squeezy integration exists but provider status needs verification.

### Distribution model
**Options:** (A) Public DMG + in-app license enforcement. (B) Gated downloads requiring purchase.
**Current leaning:** Option A — simpler, allows free trial without purchase friction.
**Status:** Pending owner decision.

## Made

### 2026-12-13: Launch workspace location
**Decision:** `docs/launch/` in the application repository.
**Rationale:** Per user specification. Keeps launch planning co-located with code.

### 2026-12-13: License enforcement stays off
**Decision:** `LicenseConfig.isEnforced = false` remains until payment infrastructure is ready.
**Rationale:** Flipping enforcement without working payment would lock out all users.
