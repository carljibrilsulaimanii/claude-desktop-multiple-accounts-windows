#!/usr/bin/env python3
"""
sync_mcp.py -- copy local MCP servers from one Claude Desktop window to another (Windows).
Author: Jibril Sulaiman (with Claude Code), 2026-12-14

Each window (data folder) keeps its own:
  - desktop extensions: "Claude Extensions/<id>/", "Claude Extensions Settings/<id>.json"
    and a row in extensions-installations.json. All three are needed.
  - servers added by hand: "mcpServers" in claude_desktop_config.json
Servers in ~/.claude.json (Claude Code) are shared by every window and need no copying.

Usage (Python 3.8+, standard library only):
  python sync_mcp.py --to  "%USERPROFILE%\\Claude-Personal"                 list, change nothing
  python sync_mcp.py --to  "%USERPROFILE%\\Claude-Personal" --copy --only linkedin
  python sync_mcp.py --from "%USERPROFILE%\\Claude-Personal" --copy --all   the other way round
--from / --to default to the main window's data folder. --only takes part of a name or id and can
be repeated; --copy needs --only or --all. --replace also refreshes servers the target already has.

Left out on purpose:
  - an extension's .venv and .claude-desktop-uv-runtime: they point at the source window's own
    Python. The target window builds its own the first time the extension starts.
  - settings saved as __encrypted__ values: only the window that saved them can read them. The
    extension is copied switched off; type them again in Settings > Extensions, then turn it on.
Never prints a key or setting value. Close the target window first: it holds these files in
memory and writes them back, so --copy refuses while it is open. Changed files are backed up as
<name>.before-mcp-sync-<time>; a replaced extension moves to "mcp-sync-backups".
"""
import argparse, datetime, glob, json, os, shutil, subprocess, sys

EXT, SET = "Claude Extensions", "Claude Extensions Settings"
REG, CFG = "extensions-installations.json", "claude_desktop_config.json"
LEAVE = (".venv", ".venv-before-rebuild", ".claude-desktop-uv-runtime", "__pycache__")
STAMP = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")


def long(p):
    """Extended-length path, so deep package folders copy."""
    p = os.path.abspath(p)
    return "\\\\?\\" + p if os.name == "nt" and not p.startswith("\\\\") else p


def main_folder():
    hits = [p for p in glob.glob(os.path.join(os.environ.get("LOCALAPPDATA", ""), "Claude-Data", "claude_*"))
            if os.path.isfile(os.path.join(p, CFG))]
    old = os.path.join(os.environ.get("APPDATA", ""), "Claude")
    if not hits and os.path.isfile(os.path.join(old, CFG)):
        hits = [old]
    if len(hits) != 1:
        sys.exit(f"Can't tell which folder is the main window's ({len(hits)} found). Pass --from and --to.")
    return hits[0]


def read(p, default):
    if not os.path.exists(p):
        return default
    try:
        with open(p, encoding="utf-8-sig") as f:
            d = json.load(f)
    except ValueError as e:
        sys.exit(f"{p} isn't valid JSON ({e}). Nothing changed.")
    if not isinstance(d, dict):
        sys.exit(f"{p} has an unexpected shape. Nothing changed.")
    return d


def write(p, data):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    if os.path.exists(p):
        shutil.copy2(p, f"{p}.before-mcp-sync-{STAMP}")
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    os.replace(p + ".tmp", p)


def rows(folder):
    r = read(os.path.join(folder, REG), {}).get("extensions")
    return r if isinstance(r, dict) else {}


def extensions(folder):
    out, reg = {}, rows(folder)
    for m in glob.glob(os.path.join(glob.escape(os.path.join(folder, EXT)), "*", "manifest.json")):
        i = os.path.basename(os.path.dirname(m))
        d = read(m, {})
        sp = os.path.join(folder, SET, i + ".json")
        out[i] = {"name": d.get("display_name") or d.get("name") or i, "version": d.get("version", "?"),
                  "settings": read(sp, {}), "complete": os.path.exists(sp) and i in reg}
    return out


def servers(folder):
    s = read(os.path.join(folder, CFG), {}).get("mcpServers")
    return {k: v for k, v in (s if isinstance(s, dict) else {}).items()
            if not (isinstance(v, dict) and v.get("extensionId"))}


def locked(v):
    if isinstance(v, str):
        return v.startswith("__encrypted__:")
    return isinstance(v, list) and any(locked(x) for x in v)


def clean_settings(s):
    """Drop values only the source window can decrypt; switch the extension off if any went."""
    s = json.loads(json.dumps(s))
    uc = s.get("userConfig")
    gone = [k for k, v in uc.items() if locked(v)] if isinstance(uc, dict) else []
    for k in gone:
        del uc[k]
    if gone:
        s["isEnabled"] = False
    return s, gone


def is_open(folder):
    """True/False, or None when it can't be told. Only the app's own main process counts."""
    if os.name != "nt":
        return None
    ps = ("Get-CimInstance Win32_Process -Filter \"Name='claude.exe'\" | Where-Object { $_.CommandLine -and "
          "$_.CommandLine -notmatch '--type=|stream-json|\\\\claude-code\\\\' -and "
          "$_.CommandLine -match 'claude-desktop.exe|\\\\app\\\\claude.exe|AnthropicClaude' } | "
          "ForEach-Object { $_.CommandLine }")
    r = subprocess.run(["powershell.exe", "-NoProfile", "-Command", ps], capture_output=True, text=True)
    if r.returncode:
        return None
    lines = [l.lower() for l in r.stdout.splitlines() if l.strip()]
    want = os.path.normcase(os.path.abspath(folder))
    if any(want in l for l in lines):
        return True
    try:
        is_main = os.path.normcase(os.path.abspath(main_folder())) == want
    except SystemExit:
        is_main = False
    return is_main and any("--user-data-dir" not in l for l in lines)


def copy_extension(src, dst, i, info):
    target = os.path.join(dst, EXT, i)
    part = os.path.join(dst, EXT + ".partial-" + STAMP)
    shutil.copytree(long(os.path.join(src, EXT, i)), long(part), ignore=shutil.ignore_patterns(*LEAVE))
    if os.path.exists(target):
        keep = os.path.join(dst, "mcp-sync-backups", f"{i}-{STAMP}")
        os.makedirs(os.path.dirname(keep), exist_ok=True)
        os.rename(long(target), long(keep))
    os.makedirs(os.path.dirname(target), exist_ok=True)
    os.rename(long(part), long(target))
    s, gone = clean_settings(info["settings"])
    write(os.path.join(dst, SET, i + ".json"), s)
    row = rows(src).get(i)
    if row:
        reg = read(os.path.join(dst, REG), {})
        if not isinstance(reg.get("extensions"), dict):
            reg["extensions"] = {}
        reg["extensions"][i] = row
        write(os.path.join(dst, REG), reg)
    return gone, bool(row)


def main():
    ap = argparse.ArgumentParser(description="Copy local MCP servers between Claude Desktop windows.")
    ap.add_argument("--from", dest="src")
    ap.add_argument("--to", dest="dst")
    ap.add_argument("--copy", action="store_true")
    ap.add_argument("--only", action="append", default=[], metavar="NAME")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--replace", action="store_true")
    a = ap.parse_args()
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass
    if not a.src and not a.dst:
        ap.error("give --to or --from: the separate window's data folder")
    src = os.path.abspath(os.path.expandvars(a.src)) if a.src else main_folder()
    dst = os.path.abspath(os.path.expandvars(a.dst)) if a.dst else main_folder()
    if os.path.normcase(src) == os.path.normcase(dst):
        ap.error("--from and --to are the same window")
    for p in (src, dst):
        if not os.path.isdir(p):
            sys.exit(f"No such data folder: {p}")
    if a.copy and not (a.only or a.all):
        ap.error("--copy needs --only NAME or --all")

    se, de, ss, ds = extensions(src), extensions(dst), servers(src), servers(dst)
    print(f"From: {src}\nTo:   {dst}\n")
    items = []
    for i, x in sorted(se.items()):
        have = de.get(i)
        state = ("missing" if not have else "incomplete" if not have["complete"]
                 else "same version" if have["version"] == x["version"] else f"has {have['version']}")
        items.append(("extension", i, x["name"], state))
        print(f"  extension  {x['name']} {x['version']}  [{i}]  target: {state}")
    for n, v in sorted(ss.items()):
        state = "missing" if n not in ds else "same" if ds[n] == v else "different"
        items.append(("server", n, n, state))
        env = ", ".join((v.get("env") or {})) if isinstance(v, dict) else ""
        print(f"  server     {n}  target: {state}" + (f"  (carries: {env})" if env else ""))
    if not items:
        print("  Nothing to copy: the source window has no extensions or hand-added servers.")
    cc = read(os.path.join(os.path.expanduser("~"), ".claude.json"), {}).get("mcpServers") or {}
    if cc:
        print("  shared already (~/.claude.json): " + ", ".join(sorted(cc)))
    if not a.copy:
        print("\nNothing changed. Add --copy with --only NAME (or --all).")
        return 0

    want = [t for t in items if a.all or any(o.lower() in (t[1] + " " + t[2]).lower() for o in a.only)]
    if not want:
        sys.exit("\nNo server matches --only.")
    todo = [t for t in want if t[3] in ("missing", "incomplete") or (a.replace and t[3] != "same")]
    for t in want:
        if t not in todo:
            print(f"  skipped {t[2]}: target {t[3]}" + ("" if t[3] == "same" else " (--replace refreshes it)"))
    if not todo:
        return 0
    state = is_open(dst)
    if state:
        sys.exit("\nThe target window is open. Quit it (system tray too) and run this again. Nothing changed.")
    if state is None:
        print("  (Couldn't check whether the target window is open. Make sure it is closed.)")

    print()
    cfg = None
    for kind, key, name, _ in todo:
        if kind == "extension":
            gone, row = copy_extension(src, dst, key, se[key])
            print(f"copied extension {name}" + ("" if row else " (no install record in the source window)"))
            if gone:
                print(f"  switched off: type again in Settings > Extensions, then turn on: {', '.join(gone)}")
        else:
            cfg = cfg if cfg is not None else read(os.path.join(dst, CFG), {})
            if not isinstance(cfg.get("mcpServers"), dict):
                cfg["mcpServers"] = {}
            cfg["mcpServers"][key] = ss[key]
            print(f"copied server {name}")
            if os.path.normcase(src) in os.path.normcase(json.dumps(ss[key]).replace("\\\\", "\\")):
                print("  warning: its command points into the source window's folder; move the program and fix the path")
    if cfg is not None:
        write(os.path.join(dst, CFG), cfg)
    print("\nOpen the target window and check Settings > Extensions and Settings > Developer.")
    print("The first start of a Python extension can take a few minutes while it builds its environment.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
