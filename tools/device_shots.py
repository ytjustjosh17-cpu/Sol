#!/usr/bin/env python3
"""Render every screen on every device size, plus one contact sheet per device.

    tools/shots.sh --devices [out_dir] [--only phone,tablet] [--jobs N] [--dp-scale 1]

(shots.sh finds Godot and calls this.) The sizes come from the one device
list, game/tests/devices.json (dp). Each device is rendered at w*k by h*k
pixels with the user arg --dp-scale=k, so the game lays it out as a w x h dp
screen. Writes <out>/<device>/*.png (every screen, as tools/shots.sh does) and
<out>/sheets/<device>.png: the key screens of that device side by side, so a
designer can look over all sizes at once. --only takes group names (phone,
fold, tablet, land, split, desktop) or device names.

The desktop group (the Windows build) is different: its sizes are window
pixels, each rendered at exactly w x h with the user args --desktop and
--ui-scale=<scale> (its "scale" is the UI scale the game picks for that
screen, DeskWindow.auto_scale(), so 2560x1440 at 1.25 lays out as 2048x1152
units and 3840x2160 at 2 as 1920x1080); --dp-scale here does not apply to it. A bare run leaves the desktop group out (the phone sizes as
before): ask for it with --only desktop, or `tools/shots.sh --desktop`.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = os.path.join(ROOT, "game")
DEVICES = os.path.join(GAME, "tests", "devices.json")

# The screens on each contact sheet (file names from tests/screenshot.gd).
KEY = ["01_earn", "02_business", "03_taxi", "06_invest_shares", "09_coin", "09e_sell",
       "11_items", "13_profile", "15_goals", "23_settings", "36_casino", "33_rebirth_tree"]
BG = (0, 20, 20)
TEXT = (226, 236, 233)
SUB = (128, 158, 154)


UNIT_DP = 1.055   # Kit.UNIT_DP: one game unit in dp


def is_desktop(dev):
    return dev.get("group") == "desktop"


def load_devices(only, path=None):
    with open(path or DEVICES, encoding="utf-8") as f:
        devs = json.load(f)["devices"]
    if only:
        want = set(only)
        devs = [d for d in devs if d["group"] in want or d["name"] in want]
    elif not path:
        devs = [d for d in devs if not is_desktop(d)]
    return devs


def size_of(dev, k):
    """Pixels to render and the user args that make the game lay it out right."""
    if is_desktop(dev):
        # The desktop build reads its scale from --ui-scale (DeskWindow), not
        # --dp-scale: without it every desktop size rendered at 1.
        return (dev["w"], dev["h"]), ["--ui-scale=%g" % float(dev.get("scale", 1)), "--desktop"]
    return (round(dev["w"] * k), round(dev["h"] * k)), ["--dp-scale=%g" % k]


def game_copy(work, name):
    """A copy of the game with its own user folder, so runs at once never share a save."""
    d = os.path.join(work, name)
    os.makedirs(d)
    with tempfile.TemporaryFile() as t:
        with tarfile.open(fileobj=t, mode="w") as tf:
            tf.add(GAME, arcname=".", filter=lambda i: None if i.name.startswith("./android/build") else i)
        t.seek(0)
        with tarfile.open(fileobj=t, mode="r") as tf:
            tf.extractall(d, filter="data") if hasattr(tarfile, "data_filter") else tf.extractall(d)
    with open(os.path.join(d, "override.cfg"), "w") as f:
        f.write('[application]\n\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="sol-shots-%d-%s"\n' % (os.getpid(), name))
    return d


def render(godot, work, out, dev, k):
    name = dev["name"]
    (w, h), args = size_of(dev, k)
    dest = os.path.join(out, name)
    os.makedirs(dest, exist_ok=True)
    gdir = game_copy(work, name)
    scr = "-screen 0 %dx%dx24" % (max(w, 1280) + 64, max(h, 1024) + 64)
    cmd = ["xvfb-run", "-a", "-s", scr, godot, "--path", gdir, "--resolution", "%dx%d" % (w, h),
           "-s", "res://tests/screenshot.gd", "--", dest] + args   # the out dir stays the first user arg
    env = dict(os.environ)
    with open(os.path.join(dest, "run.log"), "w") as log:
        try:
            subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, timeout=1200, env=env, cwd=gdir)
        except subprocess.TimeoutExpired:
            log.write("\ntimed out\n")
    shutil.rmtree(gdir, ignore_errors=True)
    shots = sorted(p for p in os.listdir(dest) if p.endswith(".png"))
    return name, (w, h), shots


def contact_sheet(out, dev, size, k):
    from PIL import Image, ImageDraw, ImageFont
    src = os.path.join(out, dev["name"])
    have = [s for s in KEY if os.path.exists(os.path.join(src, s + ".png"))]
    if not have:
        return None, []
    th = 560                                  # each screen scaled to this height
    tw = max(1, round(size[0] * th / size[1]))
    if tw > 900:                              # very wide screens: cap the width instead
        tw, th = 900, round(size[1] * 900 / size[0])
    cols = 6 if tw < 360 else (4 if tw < 600 else 3)
    rows = (len(have) + cols - 1) // cols
    pad, label = 24, 30
    head = 64
    sheet = Image.new("RGB", (pad + cols * (tw + pad), head + rows * (th + label + pad) + pad), BG)
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype(os.path.join(GAME, "assets", "fonts", "Inter-Regular.ttf"), 18)
        big = ImageFont.truetype(os.path.join(GAME, "assets", "fonts", "Inter-Regular.ttf"), 28)
    except OSError:
        font = big = ImageFont.load_default()
    if is_desktop(dev):
        head_text = "%s  %d x %d px  (desktop, scale %g)" % (dev["name"], dev["w"], dev["h"], float(dev.get("scale", 1)))
    else:
        head_text = "%s  %d x %d dp  (%s, %g px per dp)" % (dev["name"], dev["w"], dev["h"], dev["group"], k)
    d.text((pad, 18), head_text, fill=TEXT, font=big)
    odd = []
    for i, s in enumerate(have):
        im = Image.open(os.path.join(src, s + ".png")).convert("RGB")
        if im.size != tuple(size):
            odd.append("%s is %dx%d, expected %dx%d" % (s, im.size[0], im.size[1], size[0], size[1]))
        im = im.resize((tw, th), Image.LANCZOS)
        x = pad + (i % cols) * (tw + pad)
        y = head + (i // cols) * (th + label + pad)
        sheet.paste(im, (x, y))
        d.rectangle((x - 1, y - 1, x + tw, y + th), outline=SUB)
        d.text((x, y + th + 6), s, fill=SUB, font=font)
    os.makedirs(os.path.join(out, "sheets"), exist_ok=True)
    path = os.path.join(out, "sheets", dev["name"] + ".png")
    sheet.save(path)
    return path, odd


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("godot")
    ap.add_argument("out")
    ap.add_argument("--only", default="", help="groups or device names, comma separated")
    ap.add_argument("--jobs", type=int, default=2)   # more at once slows each run and screens get caught mid-slide
    ap.add_argument("--dp-scale", type=float, default=1.0, help="pixels per dp (1 = render at the dp size)")
    ap.add_argument("--devices-file", default="", help="another size list in the devices.json shape (game/tests/review_sizes.json)")
    a = ap.parse_args()
    devs = load_devices([x for x in a.only.split(",") if x], a.devices_file or None)
    if not devs:
        print("No device matches --only %s" % a.only)
        return 2
    shutil.rmtree(a.out, ignore_errors=True)
    os.makedirs(a.out)
    subprocess.run([a.godot, "--headless", "--path", GAME, "--import"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    work = tempfile.mkdtemp(prefix="sol-shots.")
    bad = 0
    try:
        with ThreadPoolExecutor(max_workers=max(1, a.jobs)) as ex:
            futs = [ex.submit(render, a.godot, work, a.out, d, a.dp_scale) for d in devs]
            for d, f in zip(devs, futs):
                name, size, shots = f.result()
                path, odd = contact_sheet(a.out, d, size, a.dp_scale)
                note = "" if path else "  (no key screens: see %s/run.log)" % os.path.join(a.out, name)
                if not path:
                    bad += 1
                for o in odd:
                    note += "\n    size: " + o
                print("%-13s %4dx%-4d %s  %3d screens%s" % (name, d["w"], d["h"], "px" if is_desktop(d) else "dp", len(shots), note))
    finally:
        shutil.rmtree(work, ignore_errors=True)
        for d in devs:
            shutil.rmtree(os.path.expanduser("~/.local/share/sol-shots-%d-%s" % (os.getpid(), d["name"])), ignore_errors=True)
    print("Contact sheets in %s" % os.path.join(a.out, "sheets"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
