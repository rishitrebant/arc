#!/bin/bash
#
# Creates ARC's permanent code-signing identity — run this ONCE.
#
#   ./scripts/make-signing-identity.sh
#
# Why: releases are otherwise signed "ad hoc", which gives every build a
# different identity. macOS ties Accessibility / Input Monitoring grants to
# that identity, so people have to re-grant (or get re-prompted forever)
# after every update. Signing every release with the SAME certificate
# keeps their grants across updates.
#
# This makes a self-signed certificate in your login keychain. It isn't a
# substitute for a Developer ID (Gatekeeper still shows the first-open
# warning), but it's stable. KEEP IT: export it from Keychain Access
# (File → Export Items → .p12) and back it up. Lose it and everyone has to
# re-grant once more.

set -euo pipefail

# System LibreSSL on purpose: Homebrew OpenSSL 3 writes a .p12 macOS cannot import.
NAME="${1:-ARC Signing}"

if security find-identity -p codesigning | grep -q "\"$NAME\""; then
    echo "✓ \"$NAME\" already exists — nothing to do."
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.conf" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF

# ~100 years: the identity must outlive every release.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 36500 \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.conf" 2>/dev/null

PASS="arc-$(/usr/bin/openssl rand -hex 8)"
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
    -out "$TMP/id.p12" -passout "pass:$PASS" 2>/dev/null

security import "$TMP/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" \
    -P "$PASS" -T /usr/bin/codesign >/dev/null

# Trust it for code signing so `codesign` accepts it without prompting.
security add-trusted-cert -r trustRoot -p codeSign \
    -k "$HOME/Library/Keychains/login.keychain-db" "$TMP/cert.pem" || true

echo "✓ Created \"$NAME\". Releases made with ./scripts/make-dmg.sh will use it."
echo "  Back it up: Keychain Access → My Certificates → \"$NAME\" → Export…"
