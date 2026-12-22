#!/usr/bin/env python3
"""seed.py HOME : an empty home with the same everyday files every time: 120 screenshots, 200 downloads.
seed.py HOME copies : 200 copies in Clipboard, once a first launch has put the tools in HOME/Gizmos."""
import json, os, plistlib, random, struct, subprocess, sys, time, zlib

home = sys.argv[1]
random.seed(7)

if sys.argv[2:] == ["copies"]:
    words = "invoice meeting budget launch design review ring edge tool agent paste note".split()
    items = [dict(id=f"id{i}", kind="text", text=" ".join(random.choices(words, k=random.randrange(5, 120))), hash=f"t{i}", time="10:00") for i in range(200)]
    os.makedirs(f"{home}/Gizmos/clipboard/.gizmate", exist_ok=True)
    json.dump({"items": json.dumps(items)}, open(f"{home}/Gizmos/clipboard/.gizmate/storage.json", "w"))
    sys.exit()

def png(path, w, h):
    rows, blocks = [], [[bytes(random.randrange(256) for _ in range(3)) for _ in range(w // 40 + 1)] for _ in range(h // 40 + 1)]
    for y in range(h):
        rows.append(b"\0" + b"".join(c * 40 for c in blocks[y // 40])[: w * 3])
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(b"".join(rows), 1)) + chunk(b"IEND", b""))

for name in ("Library/Preferences", "Library/Application Support", "Desktop", "Downloads", "Documents", "Pictures", "Gizmos"):
    os.makedirs(f"{home}/{name}", exist_ok=True)
now = time.time()
for i in range(120):
    path = f"{home}/Desktop/Screenshot 2026-11-{i % 28 + 1:02} at {9 + i % 12}.{i % 60:02}.00 AM.png"
    png(path, 2560, 1600)
    # What macOS puts on a screenshot, and how the Screenshots tool knows one.
    subprocess.run(["xattr", "-wx", "com.apple.metadata:kMDItemIsScreenCapture", plistlib.dumps(True, fmt=plistlib.FMT_BINARY).hex(), path], check=True)
    os.utime(path, (now - i * 5000,) * 2)
for i in range(200):
    path = f"{home}/Downloads/file {i:03}.{('pdf', 'zip', 'txt', 'csv')[i % 4]}"
    open(path, "w").write("sample\n" * 200)
    os.utime(path, (now - 90_000 - i * 5000,) * 2)
