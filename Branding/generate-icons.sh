#!/bin/bash
set -euo pipefail
root=StayBrowser/Assets.xcassets
mkdir -p "$root"
echo '{"info":{"author":"xcode","version":1}}' > "$root/Contents.json"
for color in Gold Sapphire Amethyst Emerald Crimson Platinum RoseGold Obsidian; do
  name="Icon$color"
  if [ "$color" = Gold ]; then name=AppIcon; fi
  dir="$root/$name.appiconset"
  mkdir -p "$dir"
  rsvg-convert -w 1024 -h 1024 "Branding/Icons/$color.svg" -o "$dir/Icon.png"
  sips -s format jpeg "$dir/Icon.png" --out "$RUNNER_TEMP/$name.jpg" >/dev/null
  sips -s format png "$RUNNER_TEMP/$name.jpg" --out "$dir/Icon.png" >/dev/null
  echo '{"images":[{"filename":"Icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$dir/Contents.json"
  preview="$root/Preview$color.imageset"
  mkdir -p "$preview"
  sips -Z 180 "$dir/Icon.png" --out "$preview/Preview.png" >/dev/null
  echo '{"images":[{"filename":"Preview.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}' > "$preview/Contents.json"
done
