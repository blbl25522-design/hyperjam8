# Build Arabic heading textures in the game's neon style and patch them into copies of the cooked -EN textures.
import subprocess, struct, os, shutil
from PIL import Image, ImageFilter, ImageChops
T = "D:/HJ8/loc/tex"
ORIG = "D:/HJ8/loc/orig/HyperJam/Content/"
STAGE = "D:/HJ8/loc/build/stage/HyperJam/Content/"
KUFI = "D:/HJ8/loc/tex/NotoKufiArabic-Medium.ttf"
SANS = "D:/HJ8/loc/fonts/NotoSansArabic-Bold.ttf"
HEADS = [  # asset path, text, style
    ("Maps/MainMenu/CharacterSelection/Textures/ChoosePlayers/ChoosePlayers-EN", "اختر اللاعبين", "neon"),
    ("Maps/MainMenu/ArenaSelection/ChooseArena/ChooseArena-EN", "اختر الساحة", "neon"),
    ("UI/TeamSelect/Textures/ChooseTeams/ChooseTeams-EN", "اختر الفرق", "neon"),
    ("Maps/MainMenu/Menus/OnlineHeading/Online-EN", "أونلاين", "neon"),
    ("Maps/MainMenu/Menus/SessionSearch/LocalWireless-EN", "لاسلكي محلي", "neon"),
    ("Maps/MainMenu/Menus/SessionSearch/PrivateOnline-EN", "أونلاين خاص", "neon"),
    ("UI/Announcements/FightAnnouncement/FightTexture-EN-FR", "قتال!", "fight"),
]
def masks(text, font, size, w, h, stroke, skew, tag):
    out = f"{T}/m_{tag}"
    open(out + ".txt", "w", encoding="utf-8-sig").write(text)
    subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "D:/HJ8/tools/artext.ps1",
                    "-TextFile", out + ".txt", "-Font", font, "-Size", str(size), "-W", str(w), "-H", str(h),
                    "-Stroke", str(stroke), "-Skew", str(skew), "-Out", out.replace("/", "\\")], check=True,
                   capture_output=True)
    return Image.open(out + "-fill.png").getchannel("A"), Image.open(out + "-stroke.png").getchannel("A")
def hgrad(w, h, stops):
    g = Image.new("RGB", (w, 1))
    for x in range(w):
        t = x / max(1, w - 1)
        for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
            if t0 <= t <= t1:
                k = (t - t0) / (t1 - t0); g.putpixel((x, 0), tuple(int(c0[i] + (c1[i] - c0[i]) * k) for i in range(3))); break
    return g.resize((w, h))
def neon(w, h, text, tag):
    fill, stroke = masks(text, KUFI, 120, w, h, 3.2, 0.14, tag)
    col = hgrad(w, h, [(0, (246, 110, 220)), (1, (175, 80, 245))])
    glow = stroke.filter(ImageFilter.GaussianBlur(7)).point(lambda v: int(v * 0.85))
    a = ImageChops.lighter(stroke, glow)
    im = col.convert("RGBA"); im.putalpha(a)
    return im
def fight(w, h, text, tag):
    fill, _ = masks(text, SANS, 520, w, h, 1, 0.22, tag)
    col = hgrad(w, h, [(0, (255, 170, 40)), (0.45, (255, 70, 120)), (1, (190, 70, 255))]).convert("RGBA")
    shadow = Image.new("RGBA", (w, h), (40, 110, 255, 0)); shadow.putalpha(fill)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    im.alpha_composite(shadow, (14, 12))
    # retro stripe cuts across the lower part of the letters
    cut = Image.new("L", (w, h), 255)
    for i, y in enumerate(range(int(h * 0.66), int(h * 0.80), 22)):
        cut.paste(0, (0, y, w, y + 6 + i * 2))
    face = col.copy(); face.putalpha(ImageChops.multiply(fill, cut))
    im.alpha_composite(face)
    return im
def patch(rel, img):
    b = bytearray(open(ORIG + rel + ".uexp", "rb").read())
    i = b.find(b"PF_B8G8R8A8"); sx, sy = struct.unpack_from("<ii", b, i - 16)
    d = i + 12 + 8 + 24
    assert img.size == (sx, sy)
    raw = img.tobytes("raw", "BGRA"); assert len(raw) == sx * sy * 4
    b[d:d + len(raw)] = raw
    os.makedirs(os.path.dirname(STAGE + rel), exist_ok=True)
    open(STAGE + rel + ".uexp", "wb").write(b)
    shutil.copy(ORIG + rel + ".uasset", STAGE + rel + ".uasset")
def main():
    prev = Image.new("RGBA", (900, 1500), (22, 12, 45, 255)); y = 0
    for rel, text, style in HEADS:
        w, h = Image.open(f"{T}/{os.path.basename(rel)}.png").size
        tag = os.path.basename(rel)
        img = neon(w, h, text, tag) if style == "neon" else fight(w, h, text, tag)
        img.save(f"{T}/ar_{tag}.png"); patch(rel, img)
        p = img if w <= 900 else img.resize((783, 387))
        prev.alpha_composite(p, (0, y)); y += p.size[1]
    prev.save(f"{T}/ar_preview.png"); print("ok")
if __name__ == "__main__":
    main()
