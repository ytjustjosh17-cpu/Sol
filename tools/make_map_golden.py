#!/usr/bin/env python3
"""Writes the town map's golden vector tile (1.8), outside Godot.

    python3 tools/make_map_golden.py        writes game/tests/fixtures/map/golden.pbf and golden.json
    python3 tools/make_map_golden.py --check  only checks the committed files are what it writes

Plain Python and a hand-written protobuf encoder (no libraries), so a mistake
shared by our GDScript writer (tests/map_fixture.gd) and reader
(scripts/mvt_reader.gd) still shows up here. Every feature is invented: no
real place, coordinate or map data. The geometry of the point, line and
polygon features is the Mapbox Vector Tile spec's own worked examples
(spec 2.1, section 4.3.5), checked against the spec's command integers.

golden.json is the expected decode, written from the shapes below (not from
decoding the tile): {layer: [{t, c, s, g: [[[x, y], ...], ...]}]} in 0..1 of
the tile (coordinates / extent). It also lists the planted strings that must
never be decoded.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "game", "tests", "fixtures", "map")
SENTINEL = "Zq Sentinel Store"


def varint(n):
    if n < 0:
        n += 1 << 64
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def zig(n):
    return (n << 1) ^ (n >> 31)


def key(field, wire):
    return varint((field << 3) | wire)


def ld(field, data):
    return key(field, 2) + varint(len(data)) + data


def packed(field, ints):
    return ld(field, b"".join(varint(i) for i in ints))


def cmd(cid, count):
    return (cid & 7) | (count << 3)


def geom_points(pts):
    out, x, y = [cmd(1, len(pts))], 0, 0
    for px, py in pts:
        out += [zig(px - x), zig(py - y)]
        x, y = px, py
    return out


def geom_lines(parts):
    out, x, y = [], 0, 0
    for part in parts:
        out.append(cmd(1, 1))
        out += [zig(part[0][0] - x), zig(part[0][1] - y)]
        x, y = part[0]
        out.append(cmd(2, len(part) - 1))
        for px, py in part[1:]:
            out += [zig(px - x), zig(py - y)]
            x, y = px, py
    return out


def geom_rings(rings):
    out, x, y = [], 0, 0
    for ring in rings:
        out.append(cmd(1, 1))
        out += [zig(ring[0][0] - x), zig(ring[0][1] - y)]
        x, y = ring[0]
        out.append(cmd(2, len(ring) - 1))
        for px, py in ring[1:]:
            out += [zig(px - x), zig(py - y)]
            x, y = px, py
        out.append(cmd(7, 1))
    return out


def area(ring):
    s = 0
    for i in range(len(ring)):
        x1, y1 = ring[i]
        x2, y2 = ring[(i + 1) % len(ring)]
        s += x1 * y2 - x2 * y1
    return s / 2


# The spec's own examples (4.3.5.1 to 4.3.5.3), command integers and all.
assert geom_points([(25, 17)]) == [9, 50, 34]
assert geom_points([(5, 7), (3, 2)]) == [17, 10, 14, 3, 9]
assert geom_lines([[(2, 2), (2, 10), (10, 10)]]) == [9, 4, 4, 18, 0, 16, 16, 0]
assert geom_lines([[(2, 2), (2, 10), (10, 10)], [(1, 1), (3, 5)]]) == [9, 4, 4, 18, 0, 16, 16, 0, 9, 17, 17, 10, 4, 8]
assert geom_rings([[(3, 6), (8, 12), (20, 34)]]) == [9, 6, 12, 18, 10, 12, 24, 44, 15]
SPEC_MULTI = [[(0, 0), (10, 0), (10, 10), (0, 10)], [(11, 11), (20, 11), (20, 20), (11, 20)], [(13, 13), (13, 17), (17, 17), (17, 13)]]
assert geom_rings(SPEC_MULTI) == [9, 0, 0, 26, 20, 0, 0, 20, 19, 0, 15, 9, 22, 2, 26, 18, 0, 0, 18, 17, 0, 15, 9, 4, 13, 26, 0, 8, 8, 0, 0, 7, 15]
assert area(SPEC_MULTI[0]) > 0 and area(SPEC_MULTI[2]) < 0


def value(v):
    if isinstance(v, bool):
        return key(7, 0) + varint(1 if v else 0)
    if isinstance(v, str):
        return ld(1, v.encode("utf-8"))
    if isinstance(v, float):
        import struct
        return key(3, 1) + struct.pack("<d", v)
    if isinstance(v, tuple) and v[0] == "sint":
        return key(6, 0) + varint(zig(v[1]))
    if isinstance(v, tuple) and v[0] == "float":
        import struct
        return key(2, 5) + struct.pack("<f", v[1])
    return key(4, 0) + varint(v)


def layer(name, extent, feats, junk=False):
    keys, vals, kix, vix = [], [], {}, {}
    body = b""
    for t, tags, geom in feats:
        tagints = []
        for k, v in tags:
            if k not in kix:
                kix[k] = len(keys)
                keys.append(k)
            vk = repr(v) + type(v).__name__
            if vk not in vix:
                vix[vk] = len(vals)
                vals.append(v)
            tagints += [kix[k], vix[vk]]
        f = key(1, 0) + varint(len(body) + 1)
        if junk:
            f += key(9, 0) + varint(300)   # an unknown field: skipped
        f += packed(2, tagints) + key(3, 0) + varint(t) + packed(4, geom)
        body += ld(2, f)
    out = key(15, 0) + varint(2) + ld(1, name.encode())
    out += body
    for k in keys:
        out += ld(3, k.encode())
    for v in vals:
        out += ld(4, value(v))
    out += key(5, 0) + varint(extent)
    if junk:
        out += ld(9, b"\x01\x02\x03")
    return out


def names():
    return [("name", SENTINEL), ("name:en", SENTINEL), ("name_en", SENTINEL), ("brand", SENTINEL)]


def build():
    expect = {}
    tile = b""

    def norm(pts, extent):
        return [[px / extent, py / extent] for px, py in pts]

    # water: a lake with an island (an outer ring and one hole).
    lake = [(400, 400), (1600, 400), (1600, 1600), (400, 1600)]
    island = [(800, 800), (800, 1200), (1200, 1200), (1200, 800)]
    assert area(lake) > 0 and area(island) < 0
    many = [(2400, 2400), (3600, 2400), (3600, 3600), (2400, 3600)]
    holes3 = [[(2500, 2500), (2500, 2700), (2700, 2700), (2700, 2500)],
              [(2900, 2500), (2900, 2700), (3100, 2700), (3100, 2500)],
              [(2700, 3100), (2700, 3300), (2900, 3300), (2900, 3100)]]
    tile += ld(3, layer("water", 4096, [
        (3, names() + [("class", "lake")], geom_rings([lake, island])),
        (3, [("class", "pond")] + names(), geom_rings([many] + holes3)),
    ], junk=True))
    expect["water"] = [
        {"t": 3, "c": "lake", "s": "", "g": [norm(lake, 4096), norm(island, 4096)]},
        {"t": 3, "c": "pond", "s": "", "g": [norm(r, 4096) for r in [many] + holes3]},
    ]
    # park: a square park, with an extent other than 4096.
    park = [(32, 32), (96, 32), (96, 96), (32, 96)]
    tile += ld(3, layer("park", 512, [(3, [("class", "park")] + names(), geom_rings([park]))]))
    expect["park"] = [{"t": 3, "c": "park", "s": "", "g": [norm(park, 512)]}]
    # transportation: two roads. One is the spec's line; the other has two
    # parts, one of them in the tile's buffer (below 0 and past the extent).
    road1 = [[(2, 2), (2, 10), (10, 10)]]
    road2 = [[(-64, 20), (4160, 20)], [(1, 1), (3, 5)]]
    tile += ld(3, layer("transportation", 4096, [
        (2, [("class", "primary"), ("brunnel", "bridge")] + names() + [("layer", ("sint", -1))], geom_lines(road1)),
        (2, names() + [("class", "minor"), ("oneway", True), ("ramp", 0)], geom_lines(road2)),
    ]))
    expect["transportation"] = [
        {"t": 2, "c": "primary", "s": "bridge", "g": [norm(p, 4096) for p in road1]},
        {"t": 2, "c": "minor", "s": "", "g": [norm(p, 4096) for p in road2]},
    ]
    # poi: three pois. The spec's point, the spec's multipoint, and one whose
    # only class-like key is "classification" (not "class": exact keys only).
    tile += ld(3, layer("poi", 4096, [
        (1, names() + [("class", "cafe"), ("rank", 3), ("height", 12.5)], geom_points([(25, 17)])),
        (1, [("class", "shop"), ("subclass", "grocery")] + names() + [("level", ("float", 1.5))], geom_points([(5, 7), (3, 2)])),
        (1, [("classification", "bank")] + names(), geom_points([(2048, 2048)])),
    ]))
    expect["poi"] = [
        {"t": 1, "c": "cafe", "s": "", "g": [norm([(25, 17)], 4096)]},
        {"t": 1, "c": "shop", "s": "grocery", "g": [norm([(5, 7), (3, 2)], 4096)]},
        {"t": 1, "c": "", "s": "", "g": [norm([(2048, 2048)], 4096)]},
    ]
    # building: the spec's polygon. No keys are read here.
    tri = [(3, 6), (8, 12), (20, 34)]
    tile += ld(3, layer("building", 4096, [(3, names() + [("render_height", 10)], geom_rings([tri]))]))
    expect["building"] = [{"t": 3, "c": "", "s": "", "g": [norm(tri, 4096)]}]
    # place: a layer never asked for, full of names.
    tile += ld(3, layer("place", 4096, [(1, [("class", "town")] + names(), geom_points([(100, 100)]))]))
    # An unknown field on the tile itself: skipped.
    tile += ld(9, b"junk")
    layers = {"water": ["class"], "park": ["class"], "transportation": ["class", "brunnel"], "poi": ["class", "subclass"], "building": []}
    return tile, {"layers": layers, "expect": expect, "never": [SENTINEL, "Zq", "Sentinel", "town"]}


def main():
    tile, doc = build()
    text = json.dumps(doc, indent=1, sort_keys=True) + "\n"
    pbf = os.path.join(OUT, "golden.pbf")
    js = os.path.join(OUT, "golden.json")
    if "--check" in sys.argv:
        ok = open(pbf, "rb").read() == tile and open(js).read() == text
        print("golden tile up to date" if ok else "golden tile out of date: run tools/make_map_golden.py")
        sys.exit(0 if ok else 1)
    os.makedirs(OUT, exist_ok=True)
    open(pbf, "wb").write(tile)
    open(js, "w").write(text)
    print("wrote %s (%d bytes) and %s" % (os.path.relpath(pbf, ROOT), len(tile), os.path.relpath(js, ROOT)))


if __name__ == "__main__":
    main()
