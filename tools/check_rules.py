#!/usr/bin/env python3
"""Project rules for Sol. Run before every commit; CI runs it on every push.

    python3 tools/check_rules.py

Each rule has an id (R1, R2 ...) that matches CLAUDE.md. Exit code 1 if any
rule is broken, with the file and line. Keep rules cheap and certain: a rule
that cries wolf gets ignored.
"""
import glob
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = os.path.join(ROOT, "game")
SCRIPTS = sorted(glob.glob(os.path.join(GAME, "scripts", "**", "*.gd"), recursive=True))
TESTS = sorted(glob.glob(os.path.join(GAME, "tests", "*.gd")))
DOCS = [os.path.join(ROOT, p) for p in ("README.md", "LICENSE", "CLAUDE.md")] + sorted(
    glob.glob(os.path.join(ROOT, "docs", "*.md")) + glob.glob(os.path.join(ROOT, "docs", "archive", "*.md")))

problems = []


def fail(rule, path, line, msg):
    rel = os.path.relpath(path, ROOT) if path else "-"
    problems.append(f"{rule}  {rel}:{line}  {msg}")


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def strings_in(line):
    return re.findall(r'"((?:[^"\\]|\\.)*)"', line)


def code_part(line):
    """The line without a trailing # comment (ignores # inside strings)."""
    out, q = [], False
    for ch in line:
        if ch == '"':
            q = not q
        if ch == "#" and not q:
            break
        out.append(ch)
    return "".join(out)


def tracked_files():
    try:
        out = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True, check=True)
        return out.stdout.splitlines()
    except Exception:
        return []


# R1  Colours come from UI tokens (ui.gd). No hex colours anywhere else.
for p in SCRIPTS:
    if p.endswith("/ui.gd"):
        continue
    for i, l in enumerate(read(p).split("\n"), 1):
        if 'Color("#' in code_part(l):
            fail("R1", p, i, "hex colour outside ui.gd; add a token to UI instead")

# R2  Every ScrollContainer ignores small finger wobble (else taps on phones fail).
for p in SCRIPTS:
    lines = read(p).split("\n")
    for i, l in enumerate(lines):
        m = re.search(r"(\w[\w\.]*)\s*:?=\s*ScrollContainer\.new\(\)", l)
        if m and not any("scroll_deadzone" in x for x in lines[i:i + 4]):
            fail("R2", p, i + 1, f"{m.group(1)} needs scroll_deadzone (see page.gd)")

# R3  Sliding or scaling animations respect Reduce motion: Motion.d(...) or a
#     function that already returns early when Motion.reduced().
for p in SCRIPTS:
    if p.endswith("/motion.gd"):
        continue
    for i, l in enumerate(read(p).split("\n"), 1):
        if re.search(r'tween_property\([^,]+,\s*"(position|scale)', l) and "Motion.d(" not in l and "reduced-checked" not in l:
            fail("R3", p, i, "position/scale tween without Motion.d(); wrap the duration")

# R4  No em dashes and no hidden Unicode in anything a person reads.
HIDDEN = re.compile("[​‌‍⁠﻿    ­‪-‮⁦-⁩]")
for p in SCRIPTS:
    for i, l in enumerate(read(p).split("\n"), 1):
        for s in strings_in(code_part(l)):
            if "—" in s:
                fail("R4", p, i, "em dash in player-facing text")
for p in SCRIPTS + DOCS:
    if not os.path.exists(p):
        continue
    for i, l in enumerate(read(p).split("\n"), 1):
        if HIDDEN.search(l):
            fail("R4", p, i, "hidden Unicode character")
for p in DOCS:
    if os.path.exists(p):
        for i, l in enumerate(read(p).split("\n"), 1):
            if "—" in l:
                fail("R4", p, i, "em dash in docs")

# R5  Licensing: Fontshare fonts (Switzer, Tanker) must never be in the repo;
#     only the OFL Inter files are allowed as font files.
for f in tracked_files():
    low = f.lower()
    if low.endswith((".ttf", ".otf", ".woff", ".woff2")) and not re.search(r"assets/fonts/inter-", low):
        fail("R5", os.path.join(ROOT, f), 0, "font file in git; Fontshare fonts are downloaded at build time")
    if "/fonts/ext/" in low:
        fail("R5", os.path.join(ROOT, f), 0, "fonts/ext is build-time only")

# R6  The app identity never changes (or every install loses its save).
ep = read(os.path.join(GAME, "export_presets.cfg"))
if 'package/unique_name="com.redsunholdings.game"' not in ep:
    fail("R6", os.path.join(GAME, "export_presets.cfg"), 0, "package name changed; installs would not update")

# R7  Saves: every field written by to_dict() is read back in load_game(),
#     and SAVE_VERSION has a matching step in _migrate().
gs_path = os.path.join(GAME, "scripts", "game_save.gd")   # 1.9 D2: saving left game_state.gd
gs = read(gs_path) + "\n" + read(os.path.join(GAME, "scripts", "game_state.gd"))
m = re.search(r"func to_dict\(\).*?return \{(.*?)\n\t\}", gs, re.S)
if m:
    keys = set(re.findall(r'"(\w+)":', m.group(1)))
    load = gs[gs.index("func load_game()"):]
    load = load[: load.index("\nfunc ", 10)]
    for k in sorted(keys - {"version", "saved_at"}):
        if f'd.get("{k}"' not in load and f'd["{k}"]' not in load and f'_field(d, "{k}"' not in load:
            fail("R7", gs_path, 0, f'save field "{k}" is never loaded')
else:
    fail("R7", gs_path, 0, "could not find to_dict()")
v = re.search(r"const SAVE_VERSION := (\d+)", gs)
if v and f"if v < {v.group(1)}:" not in gs:
    fail("R7", gs_path, 0, f"SAVE_VERSION {v.group(1)} has no 'if v < {v.group(1)}:' step in _migrate")

# R8  No throwaway files in git (agent scripts, debug scripts, overrides, keys,
#     built games: Sol.exe and its .pck).
for f in tracked_files():
    base = os.path.basename(f)
    if base.startswith(("_agent", "_dbg", "_bench", "_touch", "_stress", "_ld", "_mk")) or base == "override.cfg":
        fail("R8", os.path.join(ROOT, f), 0, "throwaway file is tracked")
    if f.lower().endswith((".keystore", ".jks", ".p12", ".pfx", ".pem", ".key", ".env")) or os.path.basename(f) in ("sol-private.txt", "github_secrets.txt"):
        fail("R8", os.path.join(ROOT, f), 0, "signing key in git (it lives in the repo Secrets)")
    if f.lower().endswith((".exe", ".pck")):
        fail("R8", os.path.join(ROOT, f), 0, "a built game in git (Sol.exe is built by CI and published, never committed)")

# R9  No leftover debug prints in game code (use GameLog instead).
for p in SCRIPTS:
    if p.endswith("/game_log.gd"):
        continue
    for i, l in enumerate(read(p).split("\n"), 1):
        if re.match(r"\s*print(_debug)?\(", l):
            fail("R9", p, i, "print() in game code; use GameLog.info()")

# R10 Every page that is pushed has a way back (super(title, true)).
for p in SCRIPTS:
    s = read(p)
    if re.search(r"^extends Page", s, re.M) and re.search(r'super\("[^"]*"\)', s):
        # Tabs (Invest, Items, ...) have no back button on purpose; they are listed here.
        if os.path.basename(p) not in ("invest_page.gd", "items_page.gd", "profile_page.gd", "business_page.gd"):
            fail("R10", p, 0, "pushed page without a back button; use super(title, true)")

# R11 The suites tools/check_all.sh runs (CI runs the same lanes) all exist,
#     and every tests/*_test.gd is in one of its lanes (a suite nobody runs
#     protects nothing). The list is read from check_all.sh, never typed twice.
_ca = read(os.path.join(ROOT, "tools", "check_all.sh"))
_full = _ca[_ca.find("else\n\tLANES=("):]
_full = _full[:_full.find("\nfi")]
_suites = set()
for _lane in re.findall(r'"[a-z]\|[01]\|([^"]+)"', _full):
    for _s in _lane.split():
        _suites.add(_s.split(":")[0])
if not _suites:
    fail("R11", os.path.join(ROOT, "tools", "check_all.sh"), 0, "could not read the test lanes")
for t in sorted(_suites):
    if not os.path.exists(os.path.join(GAME, "tests", t + ".gd")):
        fail("R11", os.path.join(ROOT, "tools", "check_all.sh"), 0, f"runs tests/{t}.gd, which is missing")
for p in TESTS:
    t = os.path.basename(p)[:-3]
    if t.endswith("_test") and t not in _suites:
        fail("R11", p, 0, "a test suite that tools/check_all.sh (and so CI) never runs")

# R12 No secrets in git: private keys, access tokens, passwords or a signing
#     key pasted as text. The real ones live only in the repo Secrets.
# R13 No private details in git: email addresses (except no-reply ones) and
#     phone numbers. Words listed one per line in the untracked file
#     .git/sol-private.txt (your name, email, town ...) are refused too (as
#     whole words, so a public user name that contains one is fine), so
#     they are checked without ever being written into the repo.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import private_words as _pw  # noqa: E402  (the shared patterns and the word list)
private_words = _pw.load(ROOT)
WORD_RES = [_pw.word_re(w) for w in private_words]
# Files that can't be read as text are skipped, except PNG pictures (their
# text chunks are read). Text assets (.svg, .tres, .import) get the private
# details check (R13) but not the key check (R12: they hold long base64 runs).
BINARY = (".png", ".jpg", ".jpeg", ".webp", ".ttf", ".otf", ".woff", ".woff2", ".ogg", ".wav", ".mp3",
          ".uid", ".res", ".scn", ".jar", ".zip", ".apk", ".keystore", ".jks", ".ico")
TEXT_ASSET = (".svg", ".tres", ".import")


def png_text(path):
    """The text chunks of a PNG (tEXt, iTXt, zTXt): where an editor puts an
    author's name or a comment."""
    import struct
    import zlib
    out = []
    try:
        b = open(path, "rb").read()
    except OSError:
        return ""
    if not b.startswith(b"\x89PNG\r\n\x1a\n"):
        return ""
    i = 8
    while i + 8 <= len(b):
        n, kind = struct.unpack(">I4s", b[i:i + 8])
        data = b[i + 8:i + 8 + n]
        if kind == b"tEXt":
            out.append(data.replace(b"\x00", b" ").decode("latin-1"))
        elif kind == b"zTXt" and b"\x00" in data:
            k, rest = data.split(b"\x00", 1)
            try:
                out.append(k.decode("latin-1") + " " + zlib.decompress(rest[1:]).decode("latin-1"))
            except zlib.error:
                out.append(k.decode("latin-1"))
        elif kind == b"iTXt" and b"\x00" in data:
            # keyword NUL, flag, method, language NUL, translated keyword NUL, text
            k, rest = data.split(b"\x00", 1)
            flag, rest = rest[:1], rest[2:]
            parts = rest.split(b"\x00", 2)
            txt = parts[-1] if len(parts) == 3 else rest
            if flag == b"\x01":
                try:
                    txt = zlib.decompress(txt)
                except zlib.error:
                    pass
            extra = parts[:2] if len(parts) == 3 else []
            out.append(" ".join(x.decode("utf-8", "replace") for x in [k] + extra + [txt]))
        elif kind == b"IEND":
            break
        i += 12 + n
    return "\n".join(out)


def scan_private(full, i, l):
    for m in _pw.EMAIL_RE.findall(l):
        if not _pw.email_ok(m):
            fail("R13", full, i, "email address in git")
    for rx in _pw.PHONE_RES:
        if rx.search(l):
            fail("R13", full, i, "phone number in git")
            break
    for rx in WORD_RES:
        if rx.search(l):
            fail("R13", full, i, "a word from .git/sol-private.txt")


for f in tracked_files():
    low = f.lower()
    full = os.path.join(ROOT, f)
    if low.endswith(".png"):
        for i, l in enumerate(png_text(full).split("\n"), 1):
            if l.strip():
                scan_private(full, i, l)
        continue
    if low.endswith(BINARY):
        continue
    try:
        text = read(full)
    except (UnicodeDecodeError, OSError):
        continue
    asset = low.endswith(TEXT_ASSET)
    for i, l in enumerate(text.split("\n"), 1):
        if not asset:
            for rx, what in _pw.TEXT_SECRET_RES:
                if rx.search(l):
                    fail("R12", full, i, what)
        scan_private(full, i, l)

# R14 Pages lay out from the shared size classes, not from how the phone is
#     held, and never fix their own content width. Page code (every script but
#     ui_kit.gd and main.gd, which decide the frame) must not read
#     Kit.landscape (use Kit.wide / Kit.cols / AdaptiveCols for columns,
#     Kit.rail for the navigation side), and must not set a width over 400
#     units as a number (custom_minimum_size.x = 600, Vector2(560, ...)): read
#     Kit.column_width() or Kit.sheet_width() instead. Add "# width-ok" to a
#     line that truly needs a fixed width. R14_FAIL = False only warns (-v
#     lists the places), while
#     pages are being moved over; set it to True once they all pass.
#     Desktop exception (the Windows build lays out for a mouse and a big
#     window): fixed widths are allowed in desktop_*.gd files, on lines marked
#     "# desktop-ok", and inside an `if Kit.desktop:` block (or its elif). It
#     never excuses Kit.landscape.
R14_FAIL = True
R14_ALLOW = ("ui_kit.gd", "main.gd")
WIDE_RES = [
    re.compile(r"custom_minimum_size\.x\s*=\s*(\d+(?:\.\d+)?)"),
    re.compile(r"(?:custom_minimum_size|\bsize)\s*=\s*Vector2i?\(\s*(\d+(?:\.\d+)?)\s*,"),
    re.compile(r"\bsize\.x\s*=\s*(\d+(?:\.\d+)?)"),
]
# `if Kit.desktop:` or `elif Kit.desktop and ...:` (never `not` or `or`: those run on phones too).
DESK_IF = re.compile(r"^\s*(?:el)?if\b(?!.*\b(?:not|or)\b).*\bKit\.desktop\b.*:\s*$")


def indent_of(line):
    return len(line) - len(line.lstrip("\t "))


r14 = []
for p in SCRIPTS:
    if os.path.basename(p) in R14_ALLOW:
        continue
    desk_file = os.path.basename(p).startswith("desktop_")
    desk_indent = -1   # inside an `if Kit.desktop:` block opened at this indent
    for i, l in enumerate(read(p).split("\n"), 1):
        code = code_part(l)
        if code.strip():
            if desk_indent >= 0 and indent_of(l) <= desk_indent:
                desk_indent = -1
            m = DESK_IF.match(code)
            if m and desk_indent < 0:
                desk_indent = indent_of(l)
        if re.search(r"\bKit\.landscape\b", code):
            r14.append(("R14", p, i, "Kit.landscape in page code; use Kit.wide / Kit.cols / AdaptiveCols, or Kit.rail"))
        if "width-ok" in l or "desktop-ok" in l or desk_file or desk_indent >= 0:
            continue
        for rx in WIDE_RES:
            for m in rx.finditer(code):
                if float(m.group(1)) > 400:
                    r14.append(("R14", p, i, "fixed width %s; use Kit.column_width() or Kit.sheet_width()" % m.group(1)))
if R14_FAIL:
    for x in r14:
        fail(*x)
elif r14 and "-v" in sys.argv:
    print("R14 warnings (not failing yet, see R14_FAIL):")
    for rule, path, line, msg in r14:
        print(f"  {rule}  {os.path.relpath(path, ROOT)}:{line}  {msg}")

# R15 The Windows save folder never changes once set, or every PC install
#     loses its save (the desktop twin of R6). The folder is
#     %APPDATA%\\<application/config/custom_user_dir_name> when
#     use_custom_user_dir is on, else %APPDATA%\\Godot\\app_userdata\\<config/name>.
#     Feature overrides (custom_user_dir_name.windows=...) count too. Tests
#     set their own folder in an untracked override.cfg, never read here.
R15_DIR = "Sol"
pg_path = os.path.join(GAME, "project.godot")
pg = read(pg_path)
custom = re.findall(r'^config/custom_user_dir_name(\.[\w.]+)?\s*=\s*"([^"]*)"', pg, re.M)
for tag, val in custom:
    if val != R15_DIR:
        fail("R15", pg_path, 0, 'Windows save folder custom_user_dir_name%s is "%s", must stay "%s"' % (tag, val, R15_DIR))
use_custom = re.search(r"^config/use_custom_user_dir(\.[\w.]+)?\s*=\s*true", pg, re.M)
if custom and not use_custom:
    fail("R15", pg_path, 0, "custom_user_dir_name is set but use_custom_user_dir is not on")
# Once there is a Windows build, the folder must be set (Sol's own folder,
# %APPDATA%\\Sol), not left to the Godot default.
if 'platform="Windows Desktop"' in ep and (not custom or not use_custom):
    fail("R15", pg_path, 0, 'the Windows build needs config/custom_user_dir_name="%s" with use_custom_user_dir on (.desktop)' % R15_DIR)
if not use_custom:
    name = re.search(r'^config/name\s*=\s*"([^"]*)"', pg, re.M)
    if not name or name.group(1) != R15_DIR:
        fail("R15", pg_path, 0, 'config/name names the Windows save folder (no custom folder set); it must stay "%s"' % R15_DIR)
if re.search(r"custom_user_dir_name", ep) and not re.search(r'custom_user_dir_name[^\n]*"%s"' % R15_DIR, ep):
    fail("R15", os.path.join(GAME, "export_presets.cfg"), 0, 'an export preset changes the save folder from "%s"' % R15_DIR)

# R18 No get_meta(key, null): Godot treats a null default as "no default", so
#     a missing key (set_meta(key, null) removes it) logs an error on every
#     call. Ask has_meta() first, or give a real default.
ALL_GD = sorted(glob.glob(os.path.join(GAME, "scripts", "**", "*.gd"), recursive=True)) + TESTS
for p in ALL_GD:
    for i, l in enumerate(read(p).split("\n"), 1):
        if re.search(r"get_meta\([^()]*,\s*null\s*\)", code_part(l)):
            fail("R18", p, i, "get_meta(..., null) logs an error when the key is missing; use has_meta() or a real default")

# R19 Text sizes come from the type scale, never typed as numbers: the size
#     given to UI.label() or a "font_size" override is Kit.fs_*(), a UI.FS_*
#     constant (the phone scale: 40, 28, 17, 15, 13) or another named
#     constant. Desktop-only sizes are fine: in desktop_*.gd and *_desk.gd
#     files, inside an `if Kit.desktop:` block, on a "# desktop-ok" line or
#     as the desktop side of `a if Kit.desktop else b`. "# size-ok" marks a
#     real exception (a preview that scales with a slider).
DESK_TERN = [re.compile(r"^(.*?)\s+if\s+not\s+(?:Kit\.)?desktop\s+else\s+(.*)$", re.S),
             re.compile(r"^(.*?)\s+if\s+(?:Kit\.)?desktop\s+else\s+(.*)$", re.S)]
SIZE_CALL = re.compile(r"\bUI\.label\(|font_size_override\(\s*\"font_size\"\s*,")


def call_args(s, start):
    """Top-level arguments of the call whose "(" ends just before start."""
    depth, cur, out, q = 0, "", [], None
    i = start
    while i < len(s):
        ch = s[i]
        if q:
            cur += ch
            if ch == "\\":
                cur += s[i + 1]
                i += 2
                continue
            if ch == q:
                q = None
        elif ch in "\"'":
            q = ch
            cur += ch
        elif ch in "([{":
            depth += 1
            cur += ch
        elif ch in ")]}":
            if depth == 0:
                out.append(cur.strip())
                return out
            depth -= 1
            cur += ch
        elif ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
        elif ch == "#" and depth >= 0:
            while i < len(s) and s[i] != "\n":
                i += 1
            continue
        else:
            cur += ch
        i += 1
    return out


def phone_side(expr):
    """The size a phone gets: the desktop branch of a ternary dropped."""
    e = expr.strip()
    m = DESK_TERN[0].match(e)
    if m:
        return m.group(1)
    m = DESK_TERN[1].match(e)
    if m:
        return m.group(2)
    return e


for p in SCRIPTS:
    base = os.path.basename(p)
    if base.startswith("desktop_") or base.endswith("_desk.gd"):
        continue
    src = read(p)
    lines = src.split("\n")
    desk_lines = set()
    desk_indent = -1
    for i, l in enumerate(lines, 1):
        code = code_part(l)
        if code.strip():
            if desk_indent >= 0 and indent_of(l) <= desk_indent:
                desk_indent = -1
            if DESK_IF.match(code) and desk_indent < 0:
                desk_indent = indent_of(l)
            elif desk_indent >= 0:
                desk_lines.add(i)
    for m in SIZE_CALL.finditer(src):
        ln = src.count("\n", 0, m.start()) + 1
        line = lines[ln - 1]
        if line.lstrip().startswith("#") or "size-ok" in line or "desktop-ok" in line or ln in desk_lines:
            continue
        a = call_args(src, m.end())
        size = a[1] if m.group(0).startswith("UI") and len(a) > 1 else (a[0] if a and not m.group(0).startswith("UI") else "")
        side = re.sub(r"\"[^\"]*\"", "", phone_side(size))
        if re.search(r"(?<![\w.])\d+(?:\.\d+)?(?![\w.])", side):
            fail("R19", p, ln, "text size %s typed as a number; use Kit.fs_*() or UI.FS_* (the type scale, DESIGN.md Type)" % size)

# R20 No has_method() on the autoloads (Game, Kit, GameLog, Updater): they are
#     ours, so the answer is always the same; a check that is always true
#     hides dead fallback code, and a typo in the name silently skips the call.
R20_AUTOLOADS = re.findall(r'^(\w+)="\*?res://', re.search(r"\[autoload\](.*?)\n\[", read(os.path.join(GAME, "project.godot")) + "\n[", re.S).group(1), re.M)
for p in ALL_GD:
    for i, l in enumerate(read(p).split("\n"), 1):
        m = re.search(r"\b(%s)\.has_method\(" % "|".join(R20_AUTOLOADS), code_part(l))
        if m:
            fail("R20", p, i, "%s.has_method(): %s is an autoload, so this is always the same answer; call it directly" % (m.group(1), m.group(1)))

# R21 A one-shot spend on the PC acts once per tap: any function under
#     scripts/pc/ (not pc_api.gd, the plain door to Game) that buys, records,
#     edits, uploads or takes an offer calls BusinessPage.once() (or
#     Light.once(), the same guard, in a script the first screen names) first, so a
#     fast double tap can't do it twice or press what slid under the finger
#     (DESIGN.md Motion). `# once-ok` on the call for one that isn't a tap.
R21_VERBS = re.compile(r"\b(?:(?:PcApi|Game)\.(buy_app|buy_part|buy_net|buy_pc|upload_video|edit_video|record_video|quick_record|accept_sponsor)|PcStyle\.(buy))\(")   # 1.8: a wallpaper
for p in SCRIPTS:
    rel = os.path.relpath(p, os.path.join(GAME, "scripts")).replace(os.sep, "/")
    if not rel.startswith("pc/") or rel == "pc/pc_api.gd":
        continue
    lines = read(p).split("\n")
    func_start = None
    funcs = []
    for i, l in enumerate(lines):
        if re.match(r"\s*(static\s+)?func\s", l):
            if func_start is not None:
                funcs.append((func_start, i))
            func_start = i
    if func_start is not None:
        funcs.append((func_start, len(lines)))
    for a, b in funcs:
        body = lines[a:b]
        if any("BusinessPage.once(" in code_part(x) or "Light.once(" in code_part(x) for x in body):
            continue
        for k, l in enumerate(body):
            m = R21_VERBS.search(code_part(l))
            if m and "once-ok" not in l:
                fail("R21", p, a + k + 1, "%s() from a tap without BusinessPage.once(): a fast double tap does it twice (DESIGN.md Motion)" % (m.group(1) or m.group(2)))

# R22 Powers of ten: floor(log(x) / log(10.0)) gives 2 for 1000 (the float
#     is 2.9999999999999996), which broke the casino's bet ladder and the
#     big-number names (1.12.x bug hunt). Add a tiny bit inside the floor
#     (`+ 1e-9`); `# log-ok` for a real exception.
R22 = re.compile(r"floor\(\s*log\(.*\)\s*/\s*log\(\s*10(\.0)?\s*\)\s*\)")
for p in SCRIPTS:
    for i, l in enumerate(read(p).split("\n")):
        c = code_part(l)
        if R22.search(c) and "1e-9" not in c and "log-ok" not in l:
            fail("R22", p, i + 1, "floor(log(x) / log(10.0)) is one short at exact powers of ten: add + 1e-9 inside the floor")

# R23 A wait close to a tap guard, then a tap: the guards are 0.35 s (a
#     pop-up's buttons), 0.4 (Landfall's HOLD_MS), 0.45 (BusinessPage.ONCE_MS)
#     and 0.5 (TradeSheet.GO_GUARD_MS), all real time. `await _settle(0.4)` or
#     `create_timer(0.5)` straight before a click lands inside the guard when
#     the screen changed a frame late on a slow machine, and the tap is eaten
#     (flaky tests, 1.12.x). Wait on the real thing (poll `held()`, the sheet,
#     the button) or well past the guard (0.7 or more); `# wait-ok` on the
#     wait for a real exception (a double tap that must land inside it).
R23_WAIT = re.compile(r"await\s+(?:create_timer\(|_settle\()\s*0?\.(?:3[5-9]\d*|4\d*|50*)\s*\)")
R23_TAP = re.compile(r"^\s*(?:\w+\s*=\s*)?(?:\w+\()?await\s+_(?:click|click_vis|tap|tap_once|click_at|double_tap)\w*\(")
for p in TESTS:
    if os.path.basename(p) == "screenshot.gd":
        continue
    L = read(p).split("\n")
    for i, l in enumerate(L[:-1]):
        if R23_WAIT.search(code_part(l)) and "wait-ok" not in l and R23_TAP.search(L[i + 1]) and "wait-ok" not in L[i + 1]:
            fail("R23", p, i + 1, "a wait near a tap guard, then a tap: poll the real condition or wait 0.7 s or more (`# wait-ok` if the tap must land inside the guard)")

# R24 A test function that waits must be called with `await`: without it the
#     suite goes on, prints "Failures: 0" and quits before the rest has run
#     (rebirth_test, 1.12.15). `# no-wait` for one meant to run beside the test.
for p in TESTS:
    t = read(p)
    waits = set()
    for m in re.finditer(r"^(?:static )?func (\w+)\([^\n]*\n((?:[\t#][^\n]*\n|\n)*)", t, re.M):
        if any(re.search(r"\bawait\b", code_part(x)) for x in m.group(2).split("\n")):
            waits.add(m.group(1))
    for i, l in enumerate(t.split("\n")):
        c = code_part(l)
        if "no-wait" in l or re.match(r"(?:static )?func ", c):
            continue
        for m in re.finditer(r"(?<![\w.])(\w+)\(", c):
            if m.group(1) in waits and not re.search(r"\bawait\b", c[:m.start()]):
                fail("R24", p, i + 1, "%s() waits, so call it with await: the suite can quit before it ends (`# no-wait` if it is meant to run alongside)" % m.group(1))

# R25 A test check that can't fail: `or true` (or `and false`, one that can't
#     pass) in the line of an _ok() or _check() (three in Landfall, 1.12.15).
R25 = re.compile(r"\b(?:or\s+true|and\s+false)\b")
for p in TESTS:
    for i, l in enumerate(read(p).split("\n")):
        c = re.sub(r'"(?:[^"\\]|\\.)*"', '""', code_part(l))
        if re.search(r"\b_(?:ok|check|soft)\(", c) and R25.search(c):
            fail("R25", p, i + 1, "this check always gives the same answer: test the real thing, or remove it")

# R26 A size-changed handler that lays out later asks Kit.layout_soon(): a deferred
#     call made by a deferred call runs in the same frame, so a layout that
#     changes the size that asked for it never ends and the game freezes (Earn
#     sideways, 1.12.18). `# layout-ok` when what it calls can't change a size.
R26_ON = re.compile(r"\b(?:resized|minimum_size_changed)\.connect\(")
R26_LATER = set()   # none left: the casino pages moved over in 1.12.19
for p in SCRIPTS:
    if os.path.basename(p) in R26_LATER:
        continue
    L = read(p).split("\n")
    for i, l in enumerate(L):
        c = code_part(l)
        m = R26_ON.search(c)
        if not m or "layout-ok" in l:
            continue
        block = [c[m.start():]]
        if c.rstrip().endswith("func():"):   # the handler's own lines
            ind = len(l) - len(l.lstrip("\t"))
            for x in L[i + 1:]:
                if x.strip() and len(x) - len(x.lstrip("\t")) <= ind:
                    break
                block.append(code_part(x))
        later = any("call_deferred" in x for x in block) or ("minimum_size_changed" in m.group(0) and "CONNECT_DEFERRED" in c)
        if later and not any("layout-ok" in x for x in L[i:i + len(block)]):
            fail("R26", p, i + 1, "a size-changed handler that lays out later must ask Kit.layout_soon(fn), which can't go round for ever (`# layout-ok` if it can't change a size)")

# R27 Number formats GDScript has: %s %c %d %o %x %X %f %v (and %%). With any
#     other (%e, %g, %u, %i) it logs an error and gives the text back as it was,
#     so every number reads the same and a check comparing them can't fail (a
#     bet's stamp and other_game_test, 1.12.23 to 25). `# format-ok` when the
#     text is never formatted.
R27 = re.compile(r"%%|%[-+]?[\d*]*(?:\.[\d*]*)?([A-Za-z])")
for p in SCRIPTS + TESTS:
    for i, l in enumerate(read(p).split("\n")):
        if "%" not in l or "format-ok" in l:
            continue
        for t in re.findall(r'"(?:[^"\\]|\\.)*"', code_part(l)):
            for m in R27.finditer(t):
                if m.group(1) and m.group(1) not in "scdoxXfv":
                    fail("R27", p, i + 1, "GDScript has no %s: use %%s, %%d or %%f (for a very big or small number, its log)" % m.group(0))

if problems:
    print("Project rules broken:\n")
    for x in problems:
        print("  " + x)
    print(f"\n{len(problems)} problem(s). See CLAUDE.md for what each rule means.")
    sys.exit(1)
print("All project rules pass (R1-R15, R18 to R27; R16 and R17 are check_history.py and check_release.py)" + (f"; R14 warns {len(r14)} times (tools/check_rules.py -v lists them)." if r14 and not R14_FAIL else "."))
