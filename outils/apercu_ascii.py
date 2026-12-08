"""Aperçu hors jeu du rendu ASCII détaillé (même calcul que rendu_detaille.gdshader).
Usage : python3 outils/apercu_ascii.py scene.png sortie.png [largeur_caractere]
L'alpha de scene.png = importance (sols ~0,45, objets 1)."""
import sys
from PIL import Image, ImageDraw, ImageFont

RAMPE = " .,:;-~=+*xoX#%@"
src = Image.open(sys.argv[1]).convert("RGBA")
cw = float(sys.argv[3]) if len(sys.argv) > 3 else 7.0
ch = cw * 1.65
police = ImageFont.truetype("polices/DejaVuSansMono.ttf", int(ch * 0.95))
out = Image.new("RGB", (int(src.width * cw), int(src.height * ch)), (0, 0, 0))
d = ImageDraw.Draw(out)
for y in range(src.height):
    for x in range(src.width):
        r, g, b, a = [v / 255 for v in src.getpixel((x, y))]
        imp = a
        lum = 0.30 * r + 0.59 * g + 0.11 * b
        lum = min(1.0, max(0.0, lum * (0.3 + (1.45 - 0.3) * imp))) ** 0.8
        k = min(int(lum * len(RAMPE)), len(RAMPE) - 1)
        m = max(r, g, b, 0.001)
        vif = [v / m * (0.45 + 0.55 * lum) for v in (r, g, b)]
        trait = [((v * 1.35) * 0.45 + w * 0.55) * (0.6 + 0.4 * imp) for v, w in zip((r, g, b), vif)]
        fond = [v * 0.42 for v in (r, g, b)]
        x0, y0 = x * cw, y * ch
        d.rectangle([x0, y0, x0 + cw, y0 + ch], fill=tuple(int(min(1, v) * 255) for v in fond))
        if RAMPE[k] != " ":
            d.text((x0, y0 + ch * 0.8), RAMPE[k], font=police, anchor="ls",
                   fill=tuple(int(min(1, v + f) * 255) for v, f in zip(trait, fond)))
out.save(sys.argv[2])
