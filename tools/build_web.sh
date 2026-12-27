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
# 1.13: the loading words, the keyboard lift and the computer layout bar go in
# just before the engine, so "Loading Sol" shows before anything big loads.
# (Inside the page, not a file of its own: the offline copy keeps the page.)
html="$(cat build/web/index.html)"
tag='<script src="index.js"></script>'
[ "$(grep -cF "$tag" build/web/index.html)" = 1 ] || { echo "The engine's page changed: no place for tools/web_page.html"; exit 1; }
printf '%s\n%s\n%s\n' "${html%%"$tag"*}" "$(cat "$ROOT/tools/web_page.html")" "$tag${html#*"$tag"}" > build/web/index.html
for want in 'id="status-progress"' 'id="status-notice"' 'statusOverlay.remove()' 'solBox' "$tag"; do
	grep -qF "$want" build/web/index.html || { echo "The engine's page changed: check tools/web_page.html ($want)"; exit 1; }
done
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
# The offline copy is whole after one visit. The first page (and the first
# after an update) isn't controlled by the worker yet, so the engine and game
# data it loaded were never kept. Once the game runs, the page asks the worker
# to fetch what's missing (export preset "Web", head_include), only if its
# cached page and the site are still that version.
cat >> "$sw" <<'EOF'

async function solFill(version) {
	const cache = await caches.open(CACHE_NAME);
	const page = await cache.match(CACHED_FILES[0]);
	if (!page || !(await page.text()).includes(`var V='${version}'`)) return;
	const site = await (await fetch(`version.json?t=${Date.now()}`, { cache: 'no-store' })).json();
	if (site.version !== version) return;
	for (const name of FULL_CACHE) {
		if (await cache.match(name)) continue;
		const response = await fetch(name, { cache: 'no-cache' });
		if (response.ok) await cache.put(name, response);
	}
}

self.addEventListener('message', (event) => {
	if (event.origin === self.origin && event.data && typeof event.data.solFill === 'string') {
		event.waitUntil(solFill(event.data.solFill).catch(() => {}));
	}
});
EOF
# The offline page (shown only when nothing is kept yet) in Sol's words and
# dark teal (ui.gd), not Godot's black one.
cat > build/web/index.offline.html <<'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="#001414">
<title>Sol is offline</title>
<style>
html { background: #001414; color: #D8E6E3; font-family: system-ui, sans-serif; }
body { margin: 0; min-height: 100vh; display: flex; flex-direction: column; align-items: center; justify-content: center; padding: 24px; box-sizing: border-box; text-align: center; }
h1 { margin: 0 0 12px; font-size: 28px; }
p { margin: 0 0 32px; max-width: 320px; line-height: 1.5; }
button { min-height: 48px; padding: 0 32px; border: 0; border-radius: 12px; background: #1C3A3B; color: #D8E6E3; font: inherit; }
</style>
</head>
<body>
<h1>You're offline</h1>
<p>Sol needs one visit online to save itself for offline play.</p>
<button type="button" onclick="location.reload()">Try again</button>
</body>
</html>
EOF
ls -la build/web
