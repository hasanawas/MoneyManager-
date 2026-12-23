#!/usr/bin/env bash
# Builds the browser preview and the public privacy policy into build/web, ready
# for GitHub Pages. Needs pandoc.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter build web --release --target lib/main_preview.dart \
  --base-href /MoneyManager-/ --no-web-resources-cdn
find build/web -name '*.symbols' -delete
touch build/web/.nojekyll
pandoc --from gfm+hard_line_breaks --to html5 --template tool/privacy_page.html \
  --metadata title=Privacy --output build/web/privacy.html PRIVACY.md
