#!/bin/bash
# Rebuilds the fonts in website/fonts. Run it after changing the Japanese text of the website: the
# Japanese font holds only the kanji that the pages use. Needs fonttools and brotli from pip.
set -euo pipefail
cd "$(dirname "$0")/.."

source="https://raw.githubusercontent.com/google/fonts/main/ofl"
out="website/fonts"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

curl -fsSL -o "$tmp/geist.ttf" "$source/geist/Geist%5Bwght%5D.ttf"
curl -fsSL -o "$out/geist-OFL.txt" "$source/geist/OFL.txt"
curl -fsSL -o "$tmp/regular.ttf" "$source/zenkakugothicnew/ZenKakuGothicNew-Regular.ttf"
curl -fsSL -o "$tmp/bold.ttf" "$source/zenkakugothicnew/ZenKakuGothicNew-Bold.ttf"
curl -fsSL -o "$out/zen-kaku-gothic-new-OFL.txt" "$source/zenkakugothicnew/OFL.txt"

# Latin, punctuation and ⌘.
pyftsubset "$tmp/geist.ttf" --flavor=woff2 --layout-features='*' --output-file="$out/geist.woff2" \
    --unicodes=20-7E,A0-FF,2013,2014,2018-201D,2026,2318
# ASCII, all kana, the key symbols and the characters of the Japanese pages.
cat website/ja/index.html website/ja/*/index.html > "$tmp/text"
for weight in regular bold; do
    pyftsubset "$tmp/$weight.ttf" --flavor=woff2 --layout-features='*' \
        --output-file="$out/zen-kaku-gothic-new-$weight.woff2" \
        --unicodes=20-7E,3000-30FF,2318,2325,21E5,21E7 --text-file="$tmp/text"
done
