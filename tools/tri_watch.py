#!/usr/bin/env python3
"""Find which drawing call logs "Invalid polygon data, triangulation failed".

Usage: python3 tools/tri_watch.py <a COPY of game/>
then run any suite in that copy. Every draw_polygon / draw_colored_polygon
call in its scripts first checks its points the way the engine will and,
when they can't be filled, prints "TRIWATCH <file:line> n=<points> ..."
(and "TRIWATCH-TINY" for shapes under a pixel, with --tiny).

It only edits the copy it is given and refuses the repo's own game/ folder:
the check stays out of the game itself (r20, a CI error not seen again).
"""
import os
import re
import sys

HELPER = "_tri_watch.gd"


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1 or not os.path.isfile(os.path.join(args[0], "project.godot")):
        print(__doc__)
        return 2
    root = os.path.realpath(args[0])
    repo_game = os.path.realpath(os.path.join(os.path.dirname(__file__), "..", "game"))
    if root == repo_game:
        print("tri_watch: give it a copy of game/, never game/ itself")
        return 2
    tiny = "--tiny" in sys.argv
    pat = re.compile(r"draw_(colored_)?polygon\(")
    n = 0
    for dp, _, fs in os.walk(os.path.join(root, "scripts")):
        for fn in fs:
            if not fn.endswith(".gd"):
                continue
            p = os.path.join(dp, fn)
            s = open(p, encoding="utf-8").read()
            out, j = "", 0
            while True:
                m = pat.search(s, j)
                if not m:
                    out += s[j:]
                    break
                pre = s[s.rfind("\n", 0, m.start()) + 1:m.start()]
                if "func " in pre or pre.lstrip().startswith("#") or '"' in pre or "_tri_watch" in s[m.end():m.end() + 40]:
                    out += s[j:m.end()]
                    j = m.end()
                    continue
                st, d, k = m.end(), 0, m.end()
                while k < len(s):   # the end of the first argument
                    c = s[k]
                    if c in "([{":
                        d += 1
                    elif c in ")]}":
                        if d == 0:
                            break
                        d -= 1
                    elif c == "," and d == 0:
                        break
                    k += 1
                tag = "%s:%d" % (os.path.relpath(p, root), s.count("\n", 0, m.start()) + 1)
                out += s[j:st] + 'preload("res://%s").chk("%s", ' % (HELPER, tag) + s[st:k] + ")"
                j, n = k, n + 1
            open(p, "w", encoding="utf-8").write(out)
    open(os.path.join(root, HELPER), "w", encoding="utf-8").write(
        "static func chk(tag: String, pts: PackedVector2Array) -> PackedVector2Array:\n"
        "\tif pts.size() >= 3:\n"
        "\t\tif Geometry2D.triangulate_polygon(pts).is_empty():\n"
        "\t\t\tprinterr(\"TRIWATCH \", tag, \" n=\", pts.size(), \" \", pts.slice(0, 10))\n"
        + ("\t\tvar lo := pts[0]\n\t\tvar hi := pts[0]\n\t\tfor q in pts:\n\t\t\tlo = lo.min(q)\n\t\t\thi = hi.max(q)\n"
           "\t\tif (hi - lo).x < 1.0 or (hi - lo).y < 1.0:\n"
           "\t\t\tprinterr(\"TRIWATCH-TINY \", tag, \" size=\", hi - lo, \" at=\", lo)\n" if tiny else "")
        + "\treturn pts\n")
    print("tri_watch: %d calls watched in %s" % (n, root))
    return 0


if __name__ == "__main__":
    sys.exit(main())
