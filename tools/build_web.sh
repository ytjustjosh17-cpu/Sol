#!/usr/bin/env bash
# Builds Sol for the browser into game/build/web (1.9). Used by CI (the
# build_web job and the Deploy web workflow) and by hand.
#   tools/build_web.sh            (Godot 4.4.1 as `godot`, or G=/path/to/godot)
# Godot's single-threaded web export: no special browser headers needed. The
# official web template is checked by its SHA-256 (downloaded in the official
# templates file, itself checked, when missing). Fontshare's fonts are left
# out (export preset "Web"): the web uses the OFL Inter fonts.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="${G:-godot}"
WEB_TEMPLATE_SHA256=3a49cc3b1843882eee6cda6cf2ce0440acc8aa8df03a2e3941a3028e1cae9ac9
TPZ_SHA256=7a8d14ade489fd4d22f178193021fe8a876a9e51068ed4dde26dac3ae4c59a88

T="$HOME/.local/share/godot/export_templates/4.4.1.stable"
mkdir -p "$T"
if [ "$(sha256sum "$T/web_nothreads_release.zip" 2>/dev/null | cut -d' ' -f1)" != "$WEB_TEMPLATE_SHA256" ]; then
	echo "No web template (or another one): downloading the official templates."
	TMP="$(mktemp -d)"
	curl -fSL --retry 3 -o "$TMP/t.tpz" "https://github.com/godotengine/godot-builds/releases/download/4.4.1-stable/Godot_v4.4.1-stable_export_templates.tpz"
	echo "$TPZ_SHA256  $TMP/t.tpz" | sha256sum -c -
	python3 -I -c "import zipfile,sys;z=zipfile.ZipFile(sys.argv[1]);[z.extract(n, sys.argv[2]) for n in ('templates/version.txt','templates/web_nothreads_release.zip')]" "$TMP/t.tpz" "$TMP"
	cp "$TMP/templates/"* "$T/"
	rm -rf "$TMP"
fi
echo "$WEB_TEMPLATE_SHA256  $T/web_nothreads_release.zip" | sha256sum -c -

VER="$(tr -d ' \r\n' < "$ROOT/VERSION")"
case "$VER" in [0-9]*.[0-9]*.[0-9]*) ;; *) echo "VERSION is not a version: $VER"; exit 1;; esac
cd "$ROOT/game"
# CI (SOL_STAMP_VERSION=1): the game says its real version, as the APK and
# EXE builds do; by hand the checkout is left as it is.
if [ "${SOL_STAMP_VERSION:-}" = "1" ]; then
	sed -i "s|^config/version=.*|config/version=\"$VER\"|" project.godot
fi
"$G" --headless --path . --import >/dev/null 2>&1 || true
rm -rf build/web
mkdir -p build/web
"$G" --headless --path . --export-release "Web" build/web/index.html >/dev/null 2>&1 || true
for f in index.html index.js index.wasm index.pck; do
	test -s "build/web/$f" || { echo "The web export failed: $f is missing"; exit 1; }
done
# 1.10.4: the engine's browser code kept every WebGL name and sound port
# ever made, so a night left open ran the browser out of memory.
"$ROOT/tools/web_engine_fixes.sh" build/web/index.js
if grep -qaE "ext/(Switzer|Tanker)[A-Za-z-]*\.(bin|fontdata)" build/web/index.pck; then
	echo "Fontshare fonts are in the web build"; exit 1
fi
# The version the browser's Update check reads (Updater.WEB_VERSION).
printf '{"version": "%s"}\n' "$VER" > build/web/version.json
# 1.10 D3: the page knows its own version. With Sol installed (offline
# copy), it checks version.json before the game loads and, on a newer one,
# drops the offline copy and reloads once, so a release always arrives.
sed -i "s/__SOL_VERSION__/$VER/" build/web/index.html
grep -q "var V='$VER'" build/web/index.html || { echo "The page's version check is missing"; exit 1; }
for f in index.service.worker.js index.manifest.json index.offline.html; do
	test -s "build/web/$f" || { echo "The offline copy (PWA) is missing: $f"; exit 1; }
done
# 1.12.8: the offline copy holds the page as index.html, but the site is opened
# at "/": with the network off Godot's worker looked for "/", found nothing
# and the browser showed its own error. Any page visit gets index.html.
# And a copy cut off half way (game data in, engine not) gave its old game data
# to a newer release's page: a half copy is dropped, so they come together.
sw=build/web/index.service.worker.js
sed -i -e 's/let cached = await cache\.match(event\.request);/let cached = await cache.match(isNavigate ? CACHED_FILES[0] : event.request);/' \
	-e "s/^\([[:space:]]*\)if (missing) {\$/&\n\1\tawait Promise.all(['index.js'].concat(CACHEABLE_FILES).map((name) => cache.delete(name)));/" "$sw"
for want in 'cache.match(isNavigate ? CACHED_FILES[0] : event.request)' "await Promise.all(['index.js'].concat(CACHEABLE_FILES)" 'const CACHED_FILES = ["index.html"' 'const CACHEABLE_FILES = ["index.wasm","index.pck"]'; do
	grep -qF "$want" "$sw" || { echo "The offline copy's worker changed: check its fixes in build_web.sh ($want)"; exit 1; }
done
ls -la build/web
