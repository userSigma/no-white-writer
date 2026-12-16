"""Render the canonical SVG into Windows and Android icons using local Chromium and Pillow.

Run:
  python tool/generate_app_icon.py [--browser PATH] [--preview PATH]
  python tool/generate_app_icon.py --android [--browser PATH]
  python tool/generate_app_icon.py --all [--browser PATH] [--preview PATH]
No Flutter runtime dependency or online rendering service is required.
"""
from __future__ import annotations

import argparse
import html
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / 'assets/branding/app_icon.svg'
SIZES = [16, 24, 32, 48, 64, 128, 256]
RENDER_SIZE = 1024

ANDROID_RES_DIR = ROOT / 'android/app/src/main/res'
ANDROID_LEGACY_SIZES = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
}
ANDROID_ADAPTIVE_FOREGROUND_SIZES = {
    'mdpi': 108,
    'hdpi': 162,
    'xhdpi': 216,
    'xxhdpi': 324,
    'xxxhdpi': 432,
}
# 52% of the 108dp adaptive icon canvas fits the rounded-square seal cleanly inside
# the 66dp safe zone and 72dp circular/squircle visible masks without corner clipping.
ANDROID_ADAPTIVE_ARTWORK_RATIO = 0.52
ANDROID_ICON_BACKGROUND_COLOR = '#FAF9F5'


def find_browser(explicit: Path | None = None) -> Path:
    if explicit is not None:
        if not explicit.is_file():
            raise FileNotFoundError(f'Browser executable not found: {explicit}')
        return explicit.resolve()
    candidates = []
    for name in ['chrome', 'chromium', 'chromium-browser', 'msedge']:
        if path := shutil.which(name):
            candidates.append(Path(path))
    for variable in ['PROGRAMFILES', 'PROGRAMFILES(X86)', 'LOCALAPPDATA']:
        if directory := os.environ.get(variable):
            candidates.extend([
                Path(directory) / 'Google/Chrome/Application/chrome.exe',
                Path(directory) / 'Microsoft/Edge/Application/msedge.exe',
            ])
    for candidate in candidates:
        if candidate.is_file():
            return candidate.resolve()
    raise FileNotFoundError('Install Chrome/Edge or pass --browser PATH.')


def render_icon_square(browser: Path | None = None) -> Image.Image:
    """Render the canonical SVG onto a transparent 1024x1024 RGBA canvas."""
    if not SOURCE.is_file():
        raise FileNotFoundError(f'SVG source not found: {SOURCE}')
    executable = find_browser(browser)
    build = ROOT / 'build'
    build.mkdir(exist_ok=True)
    # Retain owned render/profile files under ignored build for diagnostics.
    stage = Path(tempfile.mkdtemp(prefix='svg-icon-render-', dir=build))
    page = stage / 'render.html'
    screenshot = stage / 'render.png'
    page.write_text(
        '<!doctype html><meta charset="utf-8"><style>'
        'html,body{margin:0;background:transparent;overflow:hidden}'
        f'img{{display:block;width:{RENDER_SIZE}px;height:{RENDER_SIZE}px;'
        'object-fit:contain;object-position:center}</style>'
        f'<img src="{html.escape(SOURCE.as_uri(), quote=True)}">',
        encoding='utf-8',
    )
    result = subprocess.run([
        str(executable), '--headless', '--no-first-run',
        '--no-default-browser-check', '--disable-extensions',
        '--disable-background-networking', '--disable-component-update',
        '--disable-sync', '--hide-scrollbars', '--force-device-scale-factor=1',
        '--force-color-profile=srgb', '--default-background-color=00000000',
        f'--user-data-dir={stage / "profile"}', '--window-size=1200,1200',
        '--virtual-time-budget=1000', f'--screenshot={screenshot}', page.as_uri(),
    ], capture_output=True, text=True, errors='replace', timeout=90)
    if result.returncode != 0 or not screenshot.is_file():
        raise RuntimeError(f'SVG rendering failed: {result.stderr[-2000:]}')
    with Image.open(screenshot) as rendered:
        if min(rendered.size) < RENDER_SIZE:
            raise RuntimeError(f'Unexpected browser viewport: {rendered.size}')
        square = rendered.convert('RGBA').crop((0, 0, RENDER_SIZE, RENDER_SIZE))
    if square.getpixel((0, 0))[3] != 0 or square.getextrema()[3][1] != 255:
        raise RuntimeError('Expected opaque artwork with transparent corners.')
    return square


def draw_icon(browser: Path | None = None) -> Image.Image:
    """Keep SVG filters, transparent corners and contain-fit aspect ratio."""
    square = render_icon_square(browser)
    image = square.resize((256, 256), Image.Resampling.LANCZOS)
    if image.getpixel((0, 0))[3] != 0 or image.getextrema()[3][1] != 255:
        raise RuntimeError('Expected opaque artwork with transparent corners.')
    return image


def generate_windows_icons(square: Image.Image, preview: Path | None = None) -> None:
    image = square.resize((256, 256), Image.Resampling.LANCZOS)
    if image.getpixel((0, 0))[3] != 0 or image.getextrema()[3][1] != 255:
        raise RuntimeError('Expected opaque artwork with transparent corners.')
    output = ROOT / 'windows/runner/resources/app_icon.ico'
    image.save(output, format='ICO', sizes=[(size, size) for size in SIZES])
    image.save(SOURCE.with_suffix('.png'), format='PNG')
    if preview:
        preview.parent.mkdir(parents=True, exist_ok=True)
        image.save(preview, format='PNG')
    print(f'Generated {output} from {SOURCE}')


def generate_android_icons(square: Image.Image) -> None:
    """Generate legacy mipmap icons and Android 8+ adaptive launcher icons."""
    for density, size in ANDROID_LEGACY_SIZES.items():
        mipmap_dir = ANDROID_RES_DIR / f'mipmap-{density}'
        mipmap_dir.mkdir(parents=True, exist_ok=True)
        legacy = square.resize((size, size), Image.Resampling.LANCZOS)
        legacy.save(mipmap_dir / 'ic_launcher.png', format='PNG')

    for density, canvas_size in ANDROID_ADAPTIVE_FOREGROUND_SIZES.items():
        mipmap_dir = ANDROID_RES_DIR / f'mipmap-{density}'
        mipmap_dir.mkdir(parents=True, exist_ok=True)
        artwork_size = max(1, round(canvas_size * ANDROID_ADAPTIVE_ARTWORK_RATIO))
        artwork = square.resize((artwork_size, artwork_size), Image.Resampling.LANCZOS)
        foreground = Image.new('RGBA', (canvas_size, canvas_size), (0, 0, 0, 0))
        offset = (canvas_size - artwork_size) // 2
        foreground.paste(artwork, (offset, offset), artwork)
        foreground.save(mipmap_dir / 'ic_launcher_foreground.png', format='PNG')

    values_dir = ANDROID_RES_DIR / 'values'
    values_dir.mkdir(parents=True, exist_ok=True)
    (values_dir / 'colors.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources>\n'
        f'    <color name="ic_launcher_background">{ANDROID_ICON_BACKGROUND_COLOR}</color>\n'
        '</resources>\n',
        encoding='utf-8',
    )

    anydpi_dir = ANDROID_RES_DIR / 'mipmap-anydpi-v26'
    anydpi_dir.mkdir(parents=True, exist_ok=True)
    (anydpi_dir / 'ic_launcher.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '</adaptive-icon>\n',
        encoding='utf-8',
    )
    print(f'Generated Android launcher icons and adaptive resources under {ANDROID_RES_DIR}')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--browser', type=Path, help='Local Chrome/Edge executable')
    parser.add_argument('--preview', type=Path, help='Additional PNG preview path')
    parser.add_argument(
        '--android',
        action='store_true',
        help='Generate Android launcher and adaptive icons',
    )
    parser.add_argument(
        '--all',
        action='store_true',
        help='Generate both Windows and Android icons',
    )
    args = parser.parse_args()

    square = render_icon_square(args.browser)
    if args.all:
        generate_windows_icons(square, args.preview)
        generate_android_icons(square)
    elif args.android:
        generate_android_icons(square)
    else:
        generate_windows_icons(square, args.preview)


if __name__ == '__main__':
    main()
