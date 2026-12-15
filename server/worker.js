// ARC licence server — Cloudflare Worker (free tier).
//
//   POST /activate    {key, machine, device}  -> {token} | {error}
//   POST /validate    {token, machine}        -> {token} | {revoked:true}
//   POST /deactivate  {token, machine}        -> {ok:true}
//   GET  /appcast.xml                         -> Sparkle feed (from R2)
//   GET  /download/<file>   Authorization: Bearer <token>  -> DMG (from R2)
//
// Tokens are "<base64url payload>.<base64url Ed25519 signature>"; the app
// checks them with the public key, so the app works offline.

const enc = new TextEncoder();
const b64u = (buf) =>
  btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const unb64u = (s) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
const json = (o, status = 200) =>
  new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json" } });

async function sha(text) {
  return [...new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(text)))]
    .map((b) => b.toString(16).padStart(2, "0")).join("");
}

// Ed25519 private key: raw 32-byte seed in base64 -> PKCS8 wrapper.
async function signingKey(env) {
  const seed = Uint8Array.from(atob(env.SIGNING_PRIVATE_KEY.trim()), (c) => c.charCodeAt(0));
  const prefix = Uint8Array.from([0x30,0x2e,0x02,0x01,0x00,0x30,0x05,0x06,0x03,0x2b,0x65,0x70,0x04,0x22,0x04,0x20]);
  const pkcs8 = new Uint8Array(prefix.length + 32);
  pkcs8.set(prefix); pkcs8.set(seed, prefix.length);
  return crypto.subtle.importKey("pkcs8", pkcs8, { name: "Ed25519" }, false, ["sign", "verify"]);
}

async function issue(env, rec, machine) {
  const now = Date.now() / 1000;
  const payload = JSON.stringify({
    key: rec.fingerprint, machine, plan: rec.plan,
    iat: now, exp: now + Number(env.TOKEN_DAYS || 10) * 86400,
    renews: rec.renews ?? null,
  });
  const data = enc.encode(payload);
  const sig = await crypto.subtle.sign("Ed25519", await signingKey(env), data);
  return `${b64u(data)}.${b64u(sig)}`;
}

async function readToken(env, token) {
  const [p, s] = String(token || "").split(".");
  if (!p || !s) return null;
  const key = await signingKey(env);
  const ok = await crypto.subtle.verify("Ed25519", key, unb64u(s), unb64u(p));
  return ok ? JSON.parse(new TextDecoder().decode(unb64u(p))) : null;
}

// Ask the payment provider whether this key is valid.
// Lemon Squeezy: POST https://api.lemonsqueezy.com/v1/licenses/validate (no API key needed).
// Swap this function to use Polar / Paddle / your own list.
async function checkWithProvider(env, key) {
  const res = await fetch("https://api.lemonsqueezy.com/v1/licenses/validate", {
    method: "POST",
    headers: { accept: "application/json", "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ license_key: key }),
  });
  const d = await res.json();
  if (!d.valid) return { valid: false, error: d.error || "That key isn't valid." };
  const status = d.license_key?.status;               // active | inactive | expired | disabled
  if (status === "expired" || status === "disabled") return { valid: false, error: "That licence has ended." };
  return { valid: true, plan: d.meta?.variant_name || "ARC", renews: d.license_key?.expires_at ? Date.parse(d.license_key.expires_at) / 1000 : null };
}

const MAX_BODY = 4096;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;

    if (request.method === "GET" && path === "/appcast.xml") {
      const o = await env.RELEASES.get("appcast.xml");
      return o ? new Response(o.body, { headers: { "content-type": "application/xml" } }) : new Response("Not found", { status: 404 });
    }

    if (request.method === "GET" && path.startsWith("/download/")) {
      const bearer = (request.headers.get("authorization") || "").replace(/^Bearer /, "");
      const claims = await readToken(env, bearer).catch(() => null);
      if (!claims || claims.exp * 1000 < Date.now() - 14 * 86400e3) return new Response("Licence required", { status: 401 });
      const file = decodeURIComponent(path.slice(10)).replace(/[^a-zA-Z0-9._-]/g, "");
      if (!file) return new Response("Not found", { status: 404 });
      const o = await env.RELEASES.get(file);
      return o ? new Response(o.body, { headers: { "content-type": "application/octet-stream" } }) : new Response("Not found", { status: 404 });
    }

    if (request.method !== "POST") return new Response("ARC", { status: 200 });

    const cl = parseInt(request.headers.get("content-length") || "0", 10);
    if (cl > MAX_BODY) return json({ error: "Request too large" }, 413);

    let body;
    try { body = await request.json(); } catch { return json({ error: "Bad request" }, 400); }

    if (path === "/activate") {
      const key = typeof body.key === "string" ? body.key.trim() : "";
      const machine = typeof body.machine === "string" ? body.machine.trim() : "";
      const device = typeof body.device === "string" ? body.device.trim().slice(0, 60) : "Mac";
      if (!key || key.length > 512 || !machine || machine.length > 128) return json({ error: "Missing key." }, 400);

      const check = await checkWithProvider(env, key);
      if (!check.valid) return json({ error: check.error }, 403);

      const fingerprint = (await sha(key)).slice(0, 12);
      const seatsKey = `seats:${fingerprint}`;
      const seats = JSON.parse((await env.SEATS.get(seatsKey)) || "{}");

      if (!seats[machine] && Object.keys(seats).length >= Number(env.MAX_SEATS || 2)) {
        return json({ error: `This key is already on ${Object.keys(seats).length} Macs. Sign one out in Settings → About first.` }, 403);
      }
      seats[machine] = { device, at: Date.now() };
      await env.SEATS.put(seatsKey, JSON.stringify(seats));

      return json({ token: await issue(env, { fingerprint, plan: check.plan, renews: check.renews }, machine) });
    }

    const claims = await readToken(env, body.token).catch(() => null);
    if (!claims || claims.machine !== body.machine) return json({ revoked: true }, 403);

    if (path === "/validate") {
      const seatsKey = `seats:${claims.key}`;
      const seats = JSON.parse((await env.SEATS.get(seatsKey)) || "{}");
      if (!seats[claims.machine]) return json({ revoked: true });
      // The key fingerprint in the token was signed by us at activation time,
      // so we trust it. Re-check with the provider that the subscription is
      // still active, using the key stored in the token's signed claims.
      // Note: the raw key is no longer stored in KV — the token carries the
      // fingerprint, and checkWithProvider is called with the original key
      // only at activation. For subscription renewals, the provider callback
      // should handle revocation. For now, seat-exists is the check.
      return json({ token: await issue(env, { fingerprint: claims.key, plan: claims.plan, renews: claims.renews }, claims.machine) });
    }

    if (path === "/deactivate") {
      const seatsKey = `seats:${claims.key}`;
      const seats = JSON.parse((await env.SEATS.get(seatsKey)) || "{}");
      delete seats[claims.machine];
      await env.SEATS.put(seatsKey, JSON.stringify(seats));
      return json({ ok: true });
    }

    return json({ error: "Not found" }, 404);
  },
};
