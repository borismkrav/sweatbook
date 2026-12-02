#!/usr/bin/env bash
# Flags bespoke styling in SwiftUI code: raw sizes/spacing, raw colors, raw fonts.
# Everything visual must come from Sweatbook/DesignSystem/Tokens (SBColor, SBType, SBSpace, SBLayout, SBSize, SBRadius, SBStroke).
#
# Usage: scripts/check-tokens.sh            (exit 1 if anything is found)
# Allowed: 0 (e.g. spacing: 0), "/ 2" and "* 2" (centering math).
# Exempt: token definitions and icon geometry (Tokens/, Icons/), and any line ending in `// token-exempt: <reason>`.

set -euo pipefail
cd "$(dirname "$0")/.."

ROOT="Sweatbook"
EXEMPT_DIRS='/DesignSystem/(Tokens|Icons)/'

files=$(find "$ROOT" -name '*.swift' | grep -Ev "$EXEMPT_DIRS" || true)
[ -z "$files" ] && exit 0

status=0
report() { # $1 = label, $2 = regex
    local hits
    hits=$(grep -nE "$2" $files \
        | grep -v 'token-exempt:' \
        | sed -E 's#[/*] 2([^0-9.]|$)#\1#g' \
        | grep -E "$2" || true)
    if [ -n "$hits" ]; then
        echo "✗ $1"
        echo "$hits" | sed 's/^/    /'
        status=1
    fi
}

NUM='([1-9][0-9]*(\.[0-9]+)?|0\.[0-9]*[1-9])'
report "Raw number in layout (use SBSpace / SBLayout / SBSize / SBRadius / SBStroke)" \
    "(\.padding|spacing:|width:|height:|minWidth:|minHeight:|maxHeight:|cornerRadius:|lineWidth:|\.offset|\.frame)[^/]*[^A-Za-z0-9_.]$NUM\b"
report "Raw color (use SBColor)" \
    'Color\((red|white|hue|hex|uiColor|\.sRGB)|UIColor\(|Color\.(red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|white|gray|black|primary|secondary)\b|\.(foregroundColor|foregroundStyle)\(\.(red|orange|yellow|green|blue|white|gray|black|primary|secondary)'
report "Raw font (use .sbText(_:))" \
    '\.font\(|Font\.(system|custom)|\.fontWeight\(|\.kerning\(|\.tracking\('

if [ $status -eq 0 ]; then echo "✓ No bespoke styling found."; fi
exit $status
