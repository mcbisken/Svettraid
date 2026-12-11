"""Kör Svettraid i Lua 5.1 (lupa) mot tests/wowmock.lua och kör tests/tests*.lua.

Användning:  python tests/run_tests.py   (kräver: pip install lupa)
"""
import glob
import os
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ADDON = os.path.join(ROOT, "Svettraid")


def toc():
    files, version = [], None
    with open(os.path.join(ADDON, "Svettraid.toc"), encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line.startswith("## Version:"):
                version = line.split(":", 1)[1].strip()
            elif line and not line.startswith("#"):
                files.append(line.replace("\\", "/"))
    return files, version


def main():
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    g = rt.globals()
    load = rt.eval("function(src, name) local f, err = loadstring(src, name); if not f then error(err) end; return f end")

    def run_file(path, *args):
        with open(path, encoding="utf-8") as f:
            src = f.read()
        return load(src, "@" + os.path.relpath(path, ROOT).replace("\\", "/"))(*args)

    files, version = toc()
    problems = []
    for rel in files:
        if not os.path.exists(os.path.join(ADDON, rel)):
            problems.append("the TOC lists a file that does not exist: " + rel)
    if problems:
        print("\n".join(problems))
        return 1

    run_file(os.path.join(HERE, "wowmock.lua"))
    g.MOCK.version = version
    # Fånga globala skrivningar från addonet (oavsiktliga globaler = buggar)
    rt.execute('''
        GLOBAL_WRITES = {}
        setmetatable(_G, { __newindex = function(t, k, v) GLOBAL_WRITES[k] = true; rawset(t, k, v) end })
    ''')
    ns = rt.table()
    g.SVETTRAID_NS = ns
    for rel in files:
        run_file(os.path.join(ADDON, rel), "Svettraid", ns)
    rt.execute('MOCK.fire("ADDON_LOADED", "Svettraid"); MOCK.fire("PLAYER_LOGIN"); MOCK.fire("PLAYER_ENTERING_WORLD"); MOCK.tick(4)')
    errs = list(g.MOCK.errors.values())
    if errs:
        print("Fel vid inloggning:")
        for e in errs:
            print("  ", e)
    rt.execute("MOCK.errors = {}")

    # Ljudfilerna addonet pekar på ska finnas på disk
    media = [str(v) for v in ns.Sound.FILES.values()] + [str(v.file) for v in ns.OnYou.VOICES.values()]
    for name in media:
        if not os.path.exists(os.path.join(ADDON, "Media", name)):
            problems.append("sound file missing: Svettraid/Media/" + name)

    for path in sorted(glob.glob(os.path.join(HERE, "tests*.lua"))):
        run_file(path)
    rt.execute("FINISH()")

    allowed = ("SvettraidDB", "SvettraidCharDB", "SLASH_SVETTRAID1", "SLASH_SVETTRAID2", "RESULTS", "SVETTRAID_NS")
    leaks = sorted(str(k) for k in g.GLOBAL_WRITES.keys() if not str(k).startswith("Svettraid") and str(k) not in allowed)
    if leaks:
        print("Oavsiktliga globaler:", ", ".join(leaks))
    for p in problems:
        print(p)
    res = g.RESULTS
    for line in res.lines.values():
        print(line)
    return 1 if (res.fail or errs or leaks or problems) else 0


if __name__ == "__main__":
    sys.exit(main())
