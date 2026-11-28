#!/bin/sh
# Renders the README's header, figures and chips from scripts/art/*.html with headless Chrome.
set -eu

SOURCE_ROOT=$(git rev-parse --show-toplevel)
cd "$SOURCE_ROOT"

# Apple's license lets the bezel be drawn into mock-ups, not redistributed, so it stays out of git.
if [ ! -f scripts/art/bezel.png ]; then
    echo "scripts/art/bezel.png is missing: copy 'MacBook Pro M5 14-inch Space Black.png' from Bezel-MacBook-Pro-M5.dmg on developer.apple.com/design/resources" >&2
    exit 1
fi

CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
WORK=$(mktemp -d "${TMPDIR:-/tmp}/xcslot-art.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

# shoot HTML OUT WIDTH HEIGHT SCALE [transparent]
shoot() {
    background=""
    [ "${6:-}" = transparent ] && background="--default-background-color=00000000"
    # shellcheck disable=SC2086
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars \
        --user-data-dir="$WORK/profile" --force-device-scale-factor="$5" \
        --window-size="$3,$4" $background \
        --screenshot="$SOURCE_ROOT/$2" "file://$SOURCE_ROOT/$1" > /dev/null 2>&1
}

shoot scripts/art/header.html .github/assets/header.png 1600 976 1.5
shoot scripts/art/chart.html .github/assets/chart.png 1600 900 1.25

# The chips page prints its SVGs as JSON inside <pre id="out">; the browser escapes the text, so undo that.
json=$("$CHROME" --headless=new --disable-gpu --user-data-dir="$WORK/profile" --dump-dom \
    "file://$SOURCE_ROOT/scripts/art/chips.html" 2> /dev/null |
    sed -n 's/.*<pre id="out">\([^<]*\)<\/pre>.*/\1/p' |
    sed 's/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&amp;/\&/g')
[ -n "$json" ] || { echo "Chrome did not render scripts/art/chips.html" >&2; exit 1; }

mkdir -p .github/assets/chips
count=$(printf '%s' "$json" | jq 'length')
i=0
while [ "$i" -lt "$count" ]; do
    file=$(printf '%s' "$json" | jq -r ".[$i].file")
    printf '%s' "$json" | jq -j ".[$i].svg" > ".github/assets/chips/$file.svg"
    i=$((i + 1))
done
