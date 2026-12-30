"""App Store pictures: a real app screen on the app's own felt, under a two-line caption.

Usage: python3 compose.py <captures> <out>     (needs Pillow; make.sh takes the captures)
<captures>/{ko,en}/<screen>.png become <out>/{ko,en}-NN-<name>.png at the size of the capture.
"""
import json, os, re, sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '../..'))
CREAM = (255, 247, 229)  # GT.onTable

def shades():
    """The classic green felt, read from the app so a new shade reaches the store too."""
    src = open(f'{ROOT}/GlassTableDrills/Sources/GlassTableDrills/Progression/TableFelt.swift', encoding='utf-8').read()
    line = re.search(r'case \.green: Shades\((.*)\)', src).group(1)
    return {k: tuple(int(v[i:i + 2], 16) for i in (0, 2, 4)) for k, v in re.findall(r'(\w+): 0x([0-9A-F]{6})', line)}

def felt(size, colors):
    n, stops = 256, [colors['light'], colors['felt'], colors['deep']]
    small = Image.new('RGB', (n, n))
    for y in range(n):
        for x in range(n):
            t = (x + y) / (n - 1)
            a, b = (stops[0], stops[1]) if t < 1 else (stops[1], stops[2])
            small.putpixel((x, y), tuple(round(i + (j - i) * (t % 1 if t < 2 else 1)) for i, j in zip(a, b)))
    return small.resize(size, Image.BICUBIC).convert('RGBA')

def compose(capture, caption, out):
    shot = Image.open(capture).convert('RGB')
    W, H = shot.size
    k, colors = W / 1320, shades()
    px = lambda v: round(v * k)
    base = felt((W, H), colors)
    ImageDraw.Draw(base).rectangle((0, 0, W - 1, H - 1), outline=colors['rail'], width=px(18))
    lines = Image.new('RGBA', (W, H))
    ImageDraw.Draw(lines).rounded_rectangle((px(40), px(40), W - px(40), H - px(40)), px(44), outline=CREAM + (51,), width=px(4))

    width = px(1040)
    height = round(width * H / W)
    x, y, radius = (W - width) // 2, H - height - px(108), px(147)
    ImageDraw.Draw(lines).rounded_rectangle((x - px(3), y - px(3), x + width + px(2), y + height + px(2)), radius + px(3), outline=CREAM + (120,), width=px(4))
    mask = Image.new('L', (width * 2, height * 2))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, width * 2 - 1, height * 2 - 1), radius * 2, fill=255)
    base.paste(shot.resize((width, height), Image.LANCZOS), (x, y), mask.resize((width, height), Image.LANCZOS))
    base = Image.alpha_composite(base, lines)

    draw, font = ImageDraw.Draw(base), ImageFont.truetype(f'{ROOT}/GlassTable/Resources/Pretendard-Bold.otf', px(106))
    step = px(140)
    top = (px(40) + y - step * len(caption)) // 2
    for i, text in enumerate(caption):
        if draw.textlength(text, font=font) > W - 2 * px(112):
            sys.exit(f'caption too wide: {text}')
        draw.text((px(140), top + i * step), text, font=font, fill=CREAM)
    base.convert('RGB').save(out, optimize=True)

if __name__ == '__main__':
    captures, out = sys.argv[1:3]
    os.makedirs(out, exist_ok=True)
    for number, item in enumerate(json.load(open(f'{HERE}/captions.json', encoding='utf-8')), 1):
        if len(item['ko']) != len(item['en']):
            sys.exit(f"{item['name']}: captions need the same number of lines in both languages")
        for language in ('ko', 'en'):
            compose(f"{captures}/{language}/{item['screen']}.png", item[language], f"{out}/{language}-{number:02d}-{item['name']}.png")
