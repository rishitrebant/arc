#!/bin/bash
#
# Copies the LEGAL/*.md documents into Island/Core/Utilities/Tools/LegalText.swift,
# the copy the app shows in Settings → Privacy & Legal.
#
#   ./scripts/sync-legal.sh
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="Island/Core/Utilities/Tools/LegalText.swift"

emit() {
    printf '    static let %s = #"""\n' "$1"
    cat "$2"
    printf '\n"""#\n'
}

{
    echo '// Generated from the LEGAL/*.md files. Edit those, then run'
    echo '// ./scripts/sync-legal.sh to refresh this file.'
    echo
    echo 'enum LegalText {'
    echo
    emit privacy LEGAL/PRIVACY_POLICY.md
    echo
    emit terms LEGAL/TERMS_OF_USE.md
    echo
    emit notices LEGAL/THIRD_PARTY_NOTICES.md
    echo '}'
} > "$OUT"

echo "✓ $OUT updated"
