#!/usr/bin/env python3
"""Two memory fixes for the engine's browser code (index.js), 1.10.4.

Left open all night with an auto clicker, the browser version grew until the
browser ran out of memory. Both causes are in Godot 4.4.1's web glue, not in
the game:

1. WebGL names are never reused. Every buffer, vertex array, framebuffer,
   texture or sync the renderer makes gets a new number from one counter,
   and the lookup tables (GL.buffers, GL.vaos, ...) grow to that number and
   never shrink. The renderer makes and frees small buffers every frame, so
   the tables grew by about 1.5 MB a minute each on the PC layout. Now a
   freed number goes on its table's free list and the next new object
   reuses it, as a real GL driver does: the tables stay as big as what is
   alive at once.
2. Every sound played makes an AudioWorkletNode whose message port is never
   closed, so the browser keeps each one (one per tap). Now the port is
   closed when the sound ends.

Applied by tools/build_web.sh after the export. Each change must match
exactly once, so a different engine build stops the web build here instead
of shipping without the fix.

  python3 tools/web_engine_fixes.py game/build/web/index.js
"""
import sys

# The tables whose delete functions free a number (all the renderer uses).
TABLES = ("buffers", "framebuffers", "vaos", "syncs", "textures",
          "renderbuffers", "queries", "programs", "shaders")

NEW_ID_OLD = "getNewId:table=>{var ret=GL.counter++;"
NEW_ID_NEW = "getNewId:table=>{if(table.solFree&&table.solFree.length)return table.solFree.pop();var ret=GL.counter++;"

PORT_OLD = 'this._positionWorklet.port.postMessage({type:"ended"});this._positionWorklet=null'
PORT_NEW = 'this._positionWorklet.port.postMessage({type:"ended"});this._positionWorklet.port.close();this._positionWorklet=null'

MARK = "/*sol-web-fixes*/"


def patch(js: str) -> str:
    if MARK in js:
        return js   # already done (a second run changes nothing)
    swaps = [(NEW_ID_OLD, NEW_ID_NEW), (PORT_OLD, PORT_NEW)]
    for t in TABLES:
        old = "GL.%s[id]=null" % t
        swaps.append((old, "%s,(GL.%s.solFree||(GL.%s.solFree=[])).push(id)" % (old, t, t)))
    for old, new in swaps:
        n = js.count(old)
        if n != 1:
            raise SystemExit("web_engine_fixes: expected 1 of %r in index.js, found %d" % (old, n))
        js = js.replace(old, new)
    return MARK + js


def main() -> None:
    path = sys.argv[1] if len(sys.argv) > 1 else "game/build/web/index.js"
    with open(path, encoding="utf-8") as f:
        js = f.read()
    out = patch(js)
    with open(path, "w", encoding="utf-8") as f:
        f.write(out)
    print("web_engine_fixes: GL names reused, sound ports closed")


if __name__ == "__main__":
    main()
