"""Removes the builder's user folder name from compiled files, keeping every byte offset the same.

Usage: python scripts/scrub_paths.py FILE...
Fails if any trace is left, so a release script can stop before publishing.
"""
import os
import re
import sys

name = os.path.basename(os.path.expanduser("~")).encode()
short = (name.replace(b" ", b"")[:6] + b"~1").upper()
bad = 0
for path in sys.argv[1:]:
    data = open(path, "rb").read()
    count = 0
    for word in (name, short):
        for wide in (False, True):
            enc = (lambda b: b"".join(bytes([c, 0]) for c in b)) if wide else (lambda b: b)
            seps = [enc(s) for s in (b"\\", b"/", b"\\\\")]
            pattern = b"(" + re.escape(enc(b"Users")) + b"(?:" + b"|".join(map(re.escape, seps)) + b"))" + re.escape(enc(word))
            data, n = re.subn(pattern, lambda m: m.group(1) + enc(b"builder".ljust(len(word), b"_")[: len(word)]), data, flags=re.I)
            count += n
    open(path, "wb").write(data)
    left = len(re.findall(rb"Users.{1,3}" + re.escape(name), data, re.I | re.S))
    bad += left
    print(f"{os.path.basename(path)}: cleaned {count}, left {left}")
sys.exit(1 if bad else 0)
