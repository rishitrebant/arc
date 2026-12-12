# Selling ARC — checklist
1. Apple Developer ID ($99/yr) + notarisation (needed so Macs don't warn).
2. Choose a distinctive name and clear it (see trademark notes) before spending on branding.
3. Merchant of record (Lemon Squeezy / Polar / Paddle) — they handle global sales tax; you invoice them as an exporter of services.
4. Deploy `server/` (see its README); fill `LicenseConfig`.
5. Transitional release → private repo → enforcement release.
6. Fill the placeholders in `LEGAL/` and run `scripts/sync-legal.sh`.
