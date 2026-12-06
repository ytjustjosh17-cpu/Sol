#!/usr/bin/env python3
"""Builds game/scripts/map_world.gd: the picker's low-detail world outline.

Source: Natural Earth 1:110m land (public domain), the GeoJSON file
ne_110m_land.geojson from naturalearthdata.com. Only the outer rings'
geometry is kept: every property (and so every name field) is dropped, and
lakes (inner rings) are filled. Points are Web Mercator 0..1 (y down, the
picker's world frame), quantised to 16 bits and stored as base64.

    python3 -I tools/make_map_world.py <ne_110m_land.geojson>
"""
import base64
import json
import math
import struct
import sys
from pathlib import Path

LAT_MAX = 85.05113
OUT = Path(__file__).resolve().parent.parent / "game" / "scripts" / "map_world.gd"


def world(lon, lat):
    la = math.radians(max(-LAT_MAX, min(LAT_MAX, lat)))
    x = (lon + 180.0) / 360.0
    y = (1.0 - math.log(math.tan(la) + 1.0 / math.cos(la)) / math.pi) / 2.0
    return x, y


def q(v):
    return max(0, min(65535, round(v * 65535)))


def main(src):
    data = json.loads(Path(src).read_text(encoding="utf-8"))
    rings = []
    for f in data["features"]:
        g = f["geometry"]
        polys = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
        for p in polys:
            outer = p[0]
            pts = []
            for lon, lat in outer:
                pt = (q(world(lon, lat)[0]), q(world(lon, lat)[1]))
                if not pts or pts[-1] != pt:
                    pts.append(pt)
            if len(pts) > 1 and pts[0] == pts[-1]:
                pts.pop()
            if len(pts) >= 3:
                rings.append(pts)
    raw = b"".join(struct.pack("<HH", x, y) for r in rings for x, y in r)
    b64 = base64.b64encode(raw).decode("ascii")
    lines = [b64[i:i + 96] for i in range(0, len(b64), 96)]
    sizes = ", ".join(str(len(r)) for r in rings)
    text = (
        "class_name MapWorld\n"
        "## The picker's world outline (1.8): Natural Earth 1:110m land, public\n"
        "## domain (naturalearthdata.com). Geometry only: no names, no other\n"
        "## fields; lakes are filled. Made by tools/make_map_world.py; don't edit.\n"
        "## Points are Web Mercator 0..1 (y down), 16 bits each, base64.\n\n"
        "const RINGS := [%s]\n\n" % sizes
        + 'const LAND := """\n' + "\n".join(lines) + '\n"""\n\n'
        "static var _tris := PackedVector2Array()\n\n\n"
        "static func rings() -> Array:\n"
        "\t## Each ring as a PackedVector2Array in world 0..1.\n"
        "\tvar raw := Marshalls.base64_to_raw(LAND.replace(\"\\n\", \"\"))\n"
        "\tvar out: Array = []\n"
        "\tvar at := 0\n"
        "\tfor n in RINGS:\n"
        "\t\tvar r := PackedVector2Array()\n"
        "\t\tr.resize(n)\n"
        "\t\tfor i in n:\n"
        "\t\t\tr[i] = Vector2(raw.decode_u16(at), raw.decode_u16(at + 2)) / 65535.0\n"
        "\t\t\tat += 4\n"
        "\t\tout.append(r)\n"
        "\treturn out\n\n\n"
        "static func land_tris() -> PackedVector2Array:\n"
        "\t## The land as triangles, built once (a ring that won't split is left out).\n"
        "\tif _tris.is_empty():\n"
        "\t\tfor r in rings():\n"
        "\t\t\tvar idx := Geometry2D.triangulate_polygon(r)\n"
        "\t\t\tfor i in idx:\n"
        "\t\t\t\t_tris.append(r[i])\n"
        "\treturn _tris\n"
    )
    OUT.write_text(text, encoding="utf-8")
    print("%d rings, %d points, %d bytes of base64 -> %s" % (len(rings), sum(len(r) for r in rings), len(b64), OUT.name))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
