# Minimal UE4.22 pak v8 writer (uncompressed, unencrypted). Usage: pakwrite.py out.pak root_dir
# Files under root_dir are stored with paths relative to it (mount point ../../../).
import sys, os, struct, hashlib
def fstr(s):
    e = (s + "\0").encode("latin1"); return struct.pack("<i", len(e)) + e
def entry(off, data):
    h = hashlib.sha1(data).digest()
    return struct.pack("<qqqB", off, len(data), len(data), 0) + h + struct.pack("<BI", 0, 0)
def build(out, root):
    files = []
    for d, _, fs in os.walk(root):
        for f in fs:
            full = os.path.join(d, f); files.append((os.path.relpath(full, root).replace("\\", "/"), full))
    files.sort()
    blob = bytearray(); index = []
    for rel, full in files:
        data = open(full, "rb").read()
        off = len(blob)
        blob += entry(0, data) + data
        index.append((rel, entry(off, data)))
    ix = fstr("../../../") + struct.pack("<i", len(index))
    for rel, e in index: ix += fstr(rel) + e
    ioff = len(blob)
    foot = b"\0" * 16 + b"\0" + struct.pack("<IIqq", 0x5A6F12E1, 8, ioff, len(ix)) + hashlib.sha1(ix).digest() + b"\0" * 128
    open(out, "wb").write(bytes(blob) + ix + foot)
    print("wrote", out, len(index), "files")
if __name__ == "__main__":
    build(sys.argv[1], sys.argv[2])
