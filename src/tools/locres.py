# Read/write UE4 .locres (versions 0-3). read() -> (version, [(ns, key, srchash, text)])
import struct, uuid
MAGIC = bytes.fromhex("0E14747567 4A03FC 4A15909D C3377F1B".replace(" ", ""))
def _rs(b, p):
    n, = struct.unpack_from("<i", b, p); p += 4
    if n < 0: s = b[p:p - 2 * n].decode("utf-16le"); p += -2 * n
    else: s = b[p:p + n].decode("latin1"); p += n
    return s.rstrip("\0"), p
def _ws(s):
    if all(ord(c) < 128 for c in s):
        e = (s + "\0").encode("latin1"); return struct.pack("<i", len(e)) + e
    e = (s + "\0").encode("utf-16le"); return struct.pack("<i", -(len(e) // 2)) + e
def read(path):
    b = open(path, "rb").read(); p = 0
    if b[:16] == MAGIC:
        ver = b[16]; p = 17
    else:
        ver = 0
    if ver >= 1:
        soff, = struct.unpack_from("<q", b, p); p += 8
        q = soff; n, = struct.unpack_from("<i", b, q); q += 4
        strings = []
        for _ in range(n):
            s, q = _rs(b, q)
            if ver >= 2: q += 4
            strings.append(s)
    if ver >= 2: p += 4  # entries count
    nns, = struct.unpack_from("<I", b, p); p += 4
    out = []
    for _ in range(nns):
        if ver >= 2: p += 4
        ns, p = _rs(b, p)
        nk, = struct.unpack_from("<I", b, p); p += 4
        for _ in range(nk):
            if ver >= 2: p += 4
            key, p = _rs(b, p)
            sh, = struct.unpack_from("<I", b, p); p += 4
            if ver >= 1:
                i, = struct.unpack_from("<i", b, p); p += 4; t = strings[i]
            else:
                t, p = _rs(b, p)
            out.append((ns, key, sh, t))
    return ver, out
def _hash(s, ver):
    if ver == 2:
        import zlib
        # UE4 FCrc::StrCrc32 (per-char, 4 bytes little endian of TCHAR) - not CRC of utf8
        crc = 0xFFFFFFFF
        for ch in s:
            c = ord(ch)
            for k in range(4):
                crc = (crc >> 8) ^ _T[(crc ^ c) & 0xFF]; c >>= 8
        return crc ^ 0xFFFFFFFF
    return cityhash64to32(s.encode("utf-16le"))
_T = []
for i in range(256):
    c = i
    for _ in range(8): c = (c >> 1) ^ 0xEDB88320 if c & 1 else c >> 1
    _T.append(c)
def write(path, ver, entries, hashes=None):
    # hashes: dict (ns) / (ns,key) -> original hash values, reused so lookups still match
    nsmap = {}
    for ns, key, sh, t in entries: nsmap.setdefault(ns, []).append((key, sh, t))
    strings, sidx = [], {}
    def si(t):
        if t not in sidx: sidx[t] = len(strings); strings.append([t, 0])
        strings[sidx[t]][1] += 1; return sidx[t]
    body = b""
    if ver >= 2: body += struct.pack("<I", len(entries))
    body += struct.pack("<I", len(nsmap))
    for ns, ks in nsmap.items():
        if ver >= 2: body += struct.pack("<I", hashes[ns])
        body += _ws(ns) + struct.pack("<I", len(ks))
        for key, sh, t in ks:
            if ver >= 2: body += struct.pack("<I", hashes[(ns, key)])
            body += _ws(key) + struct.pack("<I", sh) + struct.pack("<i", si(t))
    head = MAGIC + bytes([ver])
    soff = len(head) + 8 + len(body)
    tail = struct.pack("<i", len(strings))
    for t, rc in strings: tail += _ws(t) + (struct.pack("<i", rc) if ver >= 2 else b"")
    open(path, "wb").write(head + struct.pack("<q", soff) + body + tail)
def read_hashes(path):
    b = open(path, "rb").read(); ver = b[16]; p = 17 + 8 + (4 if ver >= 2 else 0)
    h = {}
    nns, = struct.unpack_from("<I", b, p); p += 4
    for _ in range(nns):
        nh, = struct.unpack_from("<I", b, p); p += 4
        ns, p = _rs(b, p); h[ns] = nh
        nk, = struct.unpack_from("<I", b, p); p += 4
        for _ in range(nk):
            kh, = struct.unpack_from("<I", b, p); p += 4
            key, p = _rs(b, p); h[(ns, key)] = kh; p += 8
    return h
