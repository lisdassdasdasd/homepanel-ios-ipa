# 生成 App 图标（深蓝底 + 蓝色渐变圆 + 白色房子）
from PIL import Image, ImageDraw, ImageFilter

S = 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
for y in range(S):
    t = y / (S - 1)
    d.line([(0, y), (S, y)], fill=(int(15 + (10 - 15) * t), int(33 + (24 - 33) * t), int(62 + (48 - 62) * t), 255))

cx, cy, rad = S // 2, S // 2, int(S * 0.33)
circle = Image.new("RGBA", (S, S), (0, 0, 0, 0))
cd = ImageDraw.Draw(circle)
for i in range(rad, 0, -1):
    t = 1 - i / rad
    cd.ellipse([cx - i, cy - i, cx + i, cy + i],
               fill=(int(47 + (90 - 47) * t), int(124 + (209 - 124) * t), int(246 + (255 - 246) * t), 255))
img.alpha_composite(circle)

glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse([cx - rad, cy - rad, cx + rad, cy - rad + int(rad * 0.9)], fill=(255, 255, 255, 38))
img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(40)))

w = int(S * 0.20)
hx1, hx2 = cx - w, cx + w
roof_top = cy - int(S * 0.135)
eave = cy - int(S * 0.02)
body_bottom = cy + int(S * 0.135)
d = ImageDraw.Draw(img)
white = (255, 255, 255, 255)
d.polygon([(cx, roof_top), (hx2 + int(w * 0.16), eave), (hx1 - int(w * 0.16), eave)], fill=white)
d.rounded_rectangle([hx1, eave, hx2, body_bottom], radius=int(S * 0.022), fill=white)
door_w = int(w * 0.34)
door_h = int((body_bottom - eave) * 0.62)
d.rounded_rectangle([cx - door_w // 2, body_bottom - door_h, cx + door_w // 2, body_bottom],
                    radius=int(door_w * 0.18), fill=(47, 124, 246, 255))

img.save("ios/AppIcon1024.png")
img.resize((180, 180), Image.LANCZOS).save("ios/AppIcon60x60@3x.png")
img.resize((120, 120), Image.LANCZOS).save("ios/AppIcon60x60@2x.png")
print("icons ok")
