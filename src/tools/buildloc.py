# Build the Arabic patch pak: Game.locres (en culture overridden with Arabic) + Engine.locres fallback font.
# Usage: buildloc.py <translations.json or "poc"> <out.pak>
import sys, os, json, shutil
sys.path.insert(0, "D:/HJ8/tools")
import locres, pakwrite
ORIG = "D:/HJ8/loc/orig/"
STAGE = "D:/HJ8/loc/build/stage"
GAME = "HyperJam/Content/Localization/Game/en/Game.locres"
ENG = "Engine/Content/Localization/Engine/en/Engine.locres"
FONT = sys.argv[3] if len(sys.argv) > 3 else "NotoNaskhArabicUI-Regular"
def main(src, out):
    shutil.rmtree(STAGE, ignore_errors=True)
    v, e = locres.read(ORIG + GAME); h = locres.read_hashes(ORIG + GAME)
    if src == "poc":
        tr = {}
        for ns, k, sh, t in e:
            if not any(c in t for c in "{<*"): tr[ns + "\x00" + k] = "عربي " + t
    else:
        tr = {d["ns"] + "\x00" + d["key"]: d["ar"] for d in json.load(open(src, encoding="utf-8")) if d.get("ar")}
    ne = [(ns, k, sh, tr.get(ns + "\x00" + k, t)) for ns, k, sh, t in e]
    print("translated", sum(1 for a, b in zip(e, ne) if a[3] != b[3]), "of", len(e))
    os.makedirs(os.path.dirname(f"{STAGE}/{GAME}"), exist_ok=True)
    locres.write(f"{STAGE}/{GAME}", v, ne, h)
    v2, e2 = locres.read(ORIG + ENG); h2 = locres.read_hashes(ORIG + ENG)
    e2 = [(ns, k, sh, FONT if (ns, k) == ("Slate", "LegacyFallbackFont") else t) for ns, k, sh, t in e2]
    os.makedirs(os.path.dirname(f"{STAGE}/{ENG}"), exist_ok=True)
    locres.write(f"{STAGE}/{ENG}", v2, e2, h2)
    # round-trip check
    assert locres.read(f"{STAGE}/{ENG}")[1] == e2 and locres.read(f"{STAGE}/{GAME}")[1] == ne
    fdir = "D:/HJ8/loc/fonts"
    if os.path.isdir(fdir):
        for f in os.listdir(fdir):
            os.makedirs(f"{STAGE}/Engine/Content/Slate/Fonts", exist_ok=True)
            shutil.copy(os.path.join(fdir, f), f"{STAGE}/Engine/Content/Slate/Fonts/{f}")
    import mkheads  # Arabic versions of the English heading images
    mkheads.main()
    pakwrite.build(out, STAGE)
if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
