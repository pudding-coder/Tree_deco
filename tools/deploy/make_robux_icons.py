#!/usr/bin/env python3
"""로벅스 상품 아이콘(assets/robux/<key>.png, 512x512)을 그린다. 사용법: python3 tools/deploy/make_robux_icons.py"""
import math, pathlib
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
FONT = str(ROOT / 'assets/fonts/BlackHanSans-Regular.ttf')
LOOKS = {  # key: (윗글자, 큰글자, 위 색, 아래 색)
    'PassLuck': ('행운', '×2', (90, 214, 110), (20, 120, 60)),
    'PassAuto': ('자동', '돌리기', (255, 130, 180), (176, 34, 98)),
    'PassSpeed': ('대기 시간', '-30%', (90, 190, 255), (24, 84, 190)),
    'Spin50': ('룰렛', '50회', (255, 196, 70), (212, 100, 20)),
    'Spin300': ('룰렛', '300회', (255, 110, 96), (176, 24, 40)),
    'Potion1': ('물약', '1개', (196, 140, 255), (98, 46, 180)),
    'Potion5': ('물약', '5개', (160, 110, 255), (60, 26, 140)),
    'BagExpand': ('가방', '+25칸', (255, 170, 90), (160, 80, 26)),
    'EffectMagicCircle': ('트리 효과', '마법진', (120, 120, 255), (46, 30, 130)),
    'EffectLightning': ('트리 효과', '벼락', (255, 226, 90), (70, 70, 120)),
}


def star(d, x, y, r, color):  # 눈꽃
    for i in range(3):
        a = math.pi * i / 3
        d.line([(x - r * math.cos(a), y - r * math.sin(a)), (x + r * math.cos(a), y + r * math.sin(a))], fill=color, width=max(2, r // 6))


def main():
    out = ROOT / 'assets/robux'
    out.mkdir(exist_ok=True)
    for key, (small, big, top, bottom) in LOOKS.items():
        im = Image.new('RGB', (512, 512))
        d = ImageDraw.Draw(im)
        for y in range(512):
            t = y / 511
            d.line([(0, y), (512, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
        glow = Image.new('L', (512, 512))
        ImageDraw.Draw(glow).ellipse((90, 110, 422, 442), fill=110)
        im.paste((255, 255, 255), mask=glow.filter(ImageFilter.GaussianBlur(60)))
        d = ImageDraw.Draw(im)
        for x, y, r in ((74, 96, 34), (440, 84, 26), (60, 420, 24), (452, 410, 38), (256, 56, 18), (256, 462, 20)):
            star(d, x, y, r, (255, 255, 255))
        f1 = ImageFont.truetype(FONT, 84)
        size = 170
        while ImageFont.truetype(FONT, size).getlength(big) > 420:
            size -= 4
        edge = (26, 28, 62)
        d.text((256, 168), small, font=f1, fill=(255, 255, 255), stroke_width=9, stroke_fill=edge, anchor='mm')
        d.text((256, 310), big, font=ImageFont.truetype(FONT, size), fill=(255, 236, 120), stroke_width=12, stroke_fill=edge, anchor='mm')
        im.save(out / f'{key}.png', optimize=True)


if __name__ == '__main__':
    main()
