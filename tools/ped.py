#!/usr/bin/env python3
#!/usr/bin/python3
"""Apply exact-text edits to files, transparently preserving CRLF endings.

Every .lua file in this addon is stored with CRLF line endings (as are the
upstream GSE releases this fork tracks).  Ordinary editors and scripts normalise
them, which turns a three-line change into a whole-file diff and makes
comparing against an upstream checkout useless.  This tool matches anchors in
LF-normalised text and writes the file back with the endings it found.

usage: ped.py <edits.json> [repo-root]
edits.json = [{"path": "GSE/API/Storage.lua",
                "edits": [{"old": "...", "new": "..."}]}]
A match count other than exactly 1 aborts before writing anything, so a spec
either applies cleanly in full or not at all.  Keep the specs: they are the
readable record of what changed and why.
"""
import json, sys, pathlib

ROOT = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else pathlib.Path(__file__).resolve().parent.parent

def apply_file(path, edits):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    text = raw.replace("\r\n", "\n")
    for e in edits:
        old, new = e["old"], e["new"]
        n = text.count(old)
        if n != 1:
            sys.exit(f"ERROR {path}: match count {n} for anchor: {old[:70]!r}")
        text = text.replace(old, new)
    p.write_bytes(text.replace("\n", "\r\n").encode("utf-8") if crlf else text.encode("utf-8"))
    print(f"ok: {path}")

spec = json.loads(pathlib.Path(sys.argv[1]).read_text())
for item in spec:
    apply_file(item["path"], item["edits"])
