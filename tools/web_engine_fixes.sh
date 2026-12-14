#!/usr/bin/env bash
# Two memory fixes for the engine's browser code (index.js), 1.10.4.
#
# Left open all night with an auto clicker, the browser version grew until
# the browser ran out of memory. Both causes are in Godot 4.4.1's web glue,
# not in the game:
#
# 1. WebGL names are never reused. Every buffer, vertex array, framebuffer,
#    texture or sync the renderer makes gets a new number from one counter,
#    and the lookup tables (GL.buffers, GL.vaos, ...) grow to that number and
#    never shrink. The renderer makes and frees small buffers every frame
#    (about 3,600 a second on the PC layout), so the tables grew by about
#    1.5 MB a minute each. Now a freed number goes on its table's free list
#    and the next new object reuses it, as a real GL driver does: the tables
#    stay as big as what is alive at once.
# 2. Every sound played makes an AudioWorkletNode whose message port is never
#    closed, so the browser keeps each one (one per tap). Now the port is
#    closed when the sound ends.
#
# Run by tools/build_web.sh after the export (plain bash: the CI web build's
# container has no Python or Node). Each change must match exactly once, so
# a different engine build stops the web build here instead of shipping
# without the fix. A second run changes nothing.
#   tools/web_engine_fixes.sh game/build/web/index.js
set -euo pipefail
F="${1:-game/build/web/index.js}"
MARK='/*sol-web-fixes*/'
IFS= read -r -d '' JS < "$F" || true
case "$JS" in "$MARK"*) echo "web_engine_fixes: already applied"; exit 0;; esac

swap() {
	local old="$1" new="$2" rest n
	rest="${JS//"$old"/}"
	n=$(( (${#JS} - ${#rest}) / ${#old} ))
	if [ "$n" != 1 ]; then
		echo "web_engine_fixes: expected 1 of '$old' in index.js, found $n" >&2
		exit 1
	fi
	JS="${JS/"$old"/"$new"}"
}

swap 'getNewId:table=>{var ret=GL.counter++;' \
	'getNewId:table=>{if(table.solFree&&table.solFree.length)return table.solFree.pop();var ret=GL.counter++;'
swap 'this._positionWorklet.port.postMessage({type:"ended"});this._positionWorklet=null' \
	'this._positionWorklet.port.postMessage({type:"ended"});this._positionWorklet.port.close();this._positionWorklet=null'
# The tables whose delete functions free a number (all the renderer uses).
for t in buffers framebuffers vaos syncs textures renderbuffers queries programs shaders; do
	swap "GL.$t[id]=null" "GL.$t[id]=null,(GL.$t.solFree||(GL.$t.solFree=[])).push(id)"
done
printf '%s%s' "$MARK" "$JS" > "$F"
echo "web_engine_fixes: GL names reused, sound ports closed"
