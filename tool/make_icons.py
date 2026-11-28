"""Renders app icon PNGs from assets/brand/logo_source.svg using headless Chrome.
Usage: python3 tool/make_icons.py && dart run flutter_launcher_icons
"""
import re, subprocess, tempfile, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
NAVY, PAPER, AMBER = '#1F2A44', '#F3EFE6', '#E9A23B'
VB = (60, 40, 1080, 770)  # tight box around the artwork
STROKE = 2.3              # icons are viewed at ~60 px: thicken the hand-drawn line

src = (ROOT / 'assets/brand/logo_source.svg').read_text()
paths = re.findall(r'stroke-width="([\d.]+)"[^>]*d="([^"]+)"', src)


def logo(width, cx, cy):
    s = width / VB[2]
    x, y = cx - width / 2 - VB[0] * s, cy - VB[3] * s / 2 - VB[1] * s
    body = ''.join(
        f'<path d="{d}" stroke-width="{float(w) * STROKE:.1f}" stroke="{AMBER if i == 3 else PAPER}"/>'
        for i, (w, d) in enumerate(paths))
    return (f'<g transform="translate({x:.1f} {y:.1f}) scale({s:.4f})" fill="none" '
            f'stroke-linecap="round" stroke-linejoin="round">{body}</g>')


def render(name, inner, bg):
    rect = f'<rect width="1024" height="1024" fill="{bg}"/>' if bg else ''
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">{rect}{inner}</svg>'
    out = ROOT / 'assets/brand' / name
    with tempfile.NamedTemporaryFile('w', suffix='.svg', delete=False) as f:
        f.write(svg)
    html = pathlib.Path(f.name).with_suffix('.html')
    html.write_text(f'<html><body style="margin:0;background:transparent">{svg}</body></html>')
    subprocess.run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
                    '--default-background-color=00000000', '--window-size=1024,1024',
                    f'--screenshot={out}', html.as_uri()], check=True, capture_output=True)
    print('wrote', out.relative_to(ROOT))


# iOS / legacy Android: full-bleed navy square (iOS masks the corners itself).
render('icon.png', logo(800, 512, 530), NAVY)
# Android adaptive foreground: transparent, inside the 66% safe zone.
render('icon_foreground.png', logo(600, 512, 520), None)
