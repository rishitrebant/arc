# ARC licence server (Cloudflare, free tier)

One Worker + one KV namespace + one R2 bucket. Free plan limits (100k requests/day, 10 GB R2, no egress fees) are far above what you need early on.

## One-time setup
```
cd server
npm i -g wrangler && wrangler login
wrangler kv namespace create SEATS        # paste the id into wrangler.toml
wrangler r2 bucket create arc-releases
wrangler secret put SIGNING_PRIVATE_KEY   # paste contents of secrets/license-signing-private.key
wrangler deploy
```
Then put the printed `https://arc-license.<you>.workers.dev` into `LicenseConfig.apiBase`, and set `LicenseConfig.buyURL` and `supportEmail`.

**Back up `secrets/license-signing-private.key` somewhere safe (password manager).** If you lose it, you can't issue licences that existing app builds accept. If it leaks, anyone can mint licences — rotate it (new keypair, new app build).

## Payments
`checkWithProvider` in `worker.js` uses Lemon Squeezy's licence API (a merchant of record: it collects and remits sales tax/VAT worldwide and pays you out). Create a product with "licence keys" enabled, set the activation limit to 2, and set the checkout's thank-you/email to include a button `arc://activate?key=<key>`. For Polar or Paddle, only that one function changes.

## Releasing
Upload each build and the appcast to R2:
```
wrangler r2 object put arc-releases/ARC-2.3.dmg --file dist/ARC-2.3.dmg
wrangler r2 object put arc-releases/appcast.xml --file dist/appcast.xml
```
and set the appcast enclosure URL to `https://arc-license.<you>.workers.dev/download/ARC-2.3.dmg` (licence-gated), and `SUFeedURL` to `.../appcast.xml`.

## Going live checklist
1. Ship a **transitional release** whose `SUFeedURL` points to the Worker, while the GitHub repo is still public (existing installs fetch the feed from GitHub).
2. Wait until most users have updated, then make the repo private.
3. Set `LicenseConfig.isEnforced = true` in a later release.
