# Génère l'atlas des caractères de la rampe de densité (blanc sur transparent).
import sys
from PIL import Image, ImageDraw, ImageFont
rampe = " .,:;-~=+*xoX#%@"
police = ImageFont.truetype(sys.argv[1], 40)
cw, ch = 24, 40
img = Image.new("RGBA", (cw * len(rampe), ch), (255, 255, 255, 0))
d = ImageDraw.Draw(img)
for k, c in enumerate(rampe):
    bb = d.textbbox((0, 0), c, font=police)
    w = bb[2] - bb[0]
    x = k * cw + (cw - w) / 2 - bb[0]
    d.text((x, 30), c, font=police, fill=(255, 255, 255, 255), anchor="ls")
img.save(sys.argv[2])
print(len(rampe), img.size)
