"""Draws the demo camera picture (assets/demo/camera.jpg): a fictional driveway at dusk.

    python tool/demo_camera.py

Pure drawing, no photos: safe to publish. 1280×720 like a typical camera sub-stream.
"""
import random
from PIL import Image, ImageDraw, ImageFilter

W, H = 1280, 720
random.seed(7)
img = Image.new('RGB', (W, H))
d = ImageDraw.Draw(img)

# Sky: dusk gradient.
for y in range(H):
    t = y / H
    d.line([(0, y), (W, y)], fill=(int(40 + 60 * t), int(55 + 50 * t), int(90 + 30 * t)))

# Distant trees.
for x in range(-40, W + 40, 38):
    h = random.randint(150, 230)
    d.ellipse([x, 330 - h // 2, x + 90, 330 + 40], fill=(28, 44, 38))
d.rectangle([0, 340, W, H], fill=(52, 60, 56))  # lawn

# House on the right.
d.polygon([(760, 240), (1010, 120), (1260, 240)], fill=(70, 46, 42))  # roof
d.rectangle([790, 240, 1230, 470], fill=(168, 160, 146))  # wall
for wx in (830, 1110):
    d.rectangle([wx, 290, wx + 80, 370], fill=(250, 214, 140))  # lit windows
    d.line([(wx + 40, 290), (wx + 40, 370)], fill=(120, 100, 80), width=4)
d.rectangle([970, 330, 1040, 470], fill=(92, 66, 50))  # door
d.rectangle([940, 300, 1070, 312], fill=(60, 60, 60))

# Driveway with perspective.
d.polygon([(560, 360), (760, 360), (1120, H), (180, H)], fill=(98, 98, 102))
for i in range(12):
    y = 380 + i * 30
    d.line([(560 - i * 32, y), (760 + i * 30, y)], fill=(88, 88, 92), width=2)

# Fence on the left.
for x in range(0, 520, 26):
    d.rectangle([x, 360, x + 14, 470], fill=(120, 96, 70))
d.rectangle([0, 385, 520, 395], fill=(108, 86, 62))
d.rectangle([0, 440, 520, 450], fill=(108, 86, 62))

# Car on the driveway.
d.rounded_rectangle([470, 470, 860, 600], 30, fill=(36, 70, 110))
d.rounded_rectangle([540, 410, 790, 490], 26, fill=(30, 58, 92))
d.rectangle([565, 425, 765, 478], fill=(150, 180, 200))
for wx in (520, 760):
    d.ellipse([wx, 560, wx + 80, 640], fill=(20, 20, 22))
    d.ellipse([wx + 22, 582, wx + 58, 618], fill=(90, 90, 96))
d.ellipse([480, 520, 520, 550], fill=(255, 240, 200))
d.ellipse([810, 520, 850, 550], fill=(255, 240, 200))

# Lamp post light glow.
glow = Image.new('L', (W, H), 0)
ImageDraw.Draw(glow).ellipse([260, 140, 420, 300], fill=120)
img = Image.composite(Image.new('RGB', (W, H), (255, 220, 160)), img, glow.filter(ImageFilter.GaussianBlur(40)))
d = ImageDraw.Draw(img)
d.rectangle([336, 210, 344, 470], fill=(40, 40, 40))
d.ellipse([322, 196, 358, 232], fill=(255, 236, 190))

# Camera noise and overlay.
img = img.filter(ImageFilter.GaussianBlur(0.6))
d = ImageDraw.Draw(img)
d.rectangle([24, 22, 330, 58], fill=(0, 0, 0))
d.text((34, 30), '2026-11-22  16:04:12   CAM-1', fill=(235, 235, 235))

img.save('assets/demo/camera.jpg', quality=82)
print('assets/demo/camera.jpg', img.size)
