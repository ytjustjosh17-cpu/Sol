#!/usr/bin/env bash
# Fixes for the engine's browser code (index.js): two memory fixes (1.10.4),
# a save that lands when the page closes, and room for the page's own bar.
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
# 3. user:// is copied to IndexedDB on a frame after a file is closed. A
#    reload or a closed tab has no more frames, so the last save was lost.
#    window.solFlush() (called by WebHost.watch_hide after it saves) writes
#    the files changed in the last 10 s there at once, in one transaction.
#    With their folders (r7): a file kept without its folder stopped the next
#    start from reading anything ("IndexedDB not available"), and the empty
#    game it opened was then written over the good one. So a file whose folder
#    is missing now makes it, and a page that couldn't read writes nothing.
#    The engine's own copy, if one is under way, is stopped first (its next
#    one catches up): ours waited behind it, and both were lost with the page.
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
FLUSH='window.solFlush=function(force){if(!GodotFS._idbfs||!force&&window.solGone&&window.solGone())return 0;try{var db=IDBFS.dbs&&IDBFS.dbs["/userfs"];if(!db)return 0;var files=[],since=Date.now()-10000;var walk=function(d){FS.readdir(d).forEach(function(n){if(n==="."||n===".."||n==="logs")return;var p=d+"/"+n,s=FS.stat(p);if(FS.isDir(s.mode)){files.push([p,{timestamp:s.mtime,mode:s.mode}]);walk(p);}else if(s.mtime.getTime()>=since)files.push([p,{timestamp:s.mtime,mode:s.mode,contents:FS.readFile(p)}]);});};walk("/userfs");if(!files.length)return 0;[IDBFS.solRead,IDBFS.solWrite].forEach(function(t){try{if(t)t.abort();}catch(e){}});var tx=db.transaction(["FILE_DATA"],"readwrite"),st=tx.objectStore("FILE_DATA");files.forEach(function(f){st.put(f[1],f[0]);});if(tx.commit)tx.commit();return files.length;}catch(e){return -1;}};'
swap 'var GodotFS={' "${FLUSH}var GodotFS={"
# 4. Two tabs of Sol: each engine holds its own copy of the files, and the
#    copy to IndexedDB writes every file that differs, so an old tab put its
#    old game over the newer one. A tab that isn't the newest (window.solGone,
#    the page's head script) copies nothing any more.
# 5. A copy the browser refused (storage full or blocked) was only a console
#    line: window.solNoSave (WebHost.watch_no_save) tells the player.
swap 'sync:function(){if(GodotFS._syncing){' 'sync:function(){if(window.solGone&&window.solGone())return Promise.resolve();if(GodotFS._syncing){'
swap 'FS.syncfs(false,function(error){if(error){' 'FS.syncfs(false,function(error){if(error){if(window.solNoSave&&error.name!=="AbortError")window.solNoSave();'
swap '{FS.writeFile(path,entry["contents"],{canOwn:true})}' '{FS.mkdirTree(PATH.dirname(path));FS.writeFile(path,entry["contents"],{canOwn:true})}'
swap 'var transaction=db.transaction([IDBFS.DB_STORE_NAME],"readonly");' 'var transaction=IDBFS.solRead=db.transaction([IDBFS.DB_STORE_NAME],"readonly");'
swap 'var transaction=db.transaction([IDBFS.DB_STORE_NAME],"readwrite");' 'var transaction=IDBFS.solWrite=db.transaction([IDBFS.DB_STORE_NAME],"readwrite");'
swap 'transaction.onerror=transaction.onabort=e=>{done(e.target.error);' 'transaction.onerror=transaction.onabort=e=>{done(e.target.error||{name:"AbortError",message:"stopped"});'
# 6. 1.13: the page's "Reload for the computer layout" bar (tools/web_page.html)
#    takes window.solBarH pixels at the top: the game is drawn in the rest.
swap 'height=window.innerHeight*scale' 'height=(window.innerHeight-(isFullscreen?0:window.solBarH||0))*scale'
printf '%s%s' "$MARK" "$JS" > "$F"
echo "web_engine_fixes: GL names reused, sound ports closed, save flush added, one tab saves"
