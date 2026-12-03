#!/usr/bin/env python3
"""Generate Waybar GTK CSS and Hyprland Lua palette from Pywal colors.json."""
from __future__ import annotations
import json
import re
import sys
from pathlib import Path

home = Path.home()
source = Path(sys.argv[1]).expanduser() if len(sys.argv) > 1 else home / '.cache/wal/colors.json'
config = home / '.config/waybar'
cache = home / '.cache/wal'

with source.open(encoding='utf-8') as stream:
    data = json.load(stream)

colors = data.get('colors', {})
special = data.get('special', {})

def valid_color(value: object, fallback: str) -> str:
    value = str(value or fallback)
    if not re.fullmatch(r'#[0-9a-fA-F]{6}', value):
        raise ValueError(f'Invalid color in Pywal palette: {value!r}')
    return value.lower()

background = valid_color(special.get('background'), '#202127')
foreground = valid_color(special.get('foreground'), '#e6e6e9')
base = {f'color{i}': valid_color(colors.get(f'color{i}'), foreground) for i in range(16)}

css = [
    '/* Generated from ~/.cache/wal/colors.json by RyW. Do not edit manually. */',
    f'@define-color background {background};',
    f'@define-color foreground {foreground};',
    '@define-color transparent rgba(0, 0, 0, 0);',
    '@define-color transparents rgba(0, 0, 0, 0);',
]
css.extend(f'@define-color color{i} {base[f"color{i}"]};' for i in range(16))
config.mkdir(parents=True, exist_ok=True)
(config / 'wal.css').write_text('\n'.join(css) + '\n', encoding='utf-8')

# Values align with settings.lua's gradient border table (alpha is appended by Hyprland).
lua = {
    'active1': base['color1'] + 'ee',
    'active2': base['color3'] + 'ee',
    'inactive1': base['color4'] + 'aa',
    'inactive2': base['color2'] + 'aa',
}
cache.mkdir(parents=True, exist_ok=True)
(cache / 'hypr-colors.lua').write_text(
    'return {\n' + ''.join(f'  {key} = "{value}",\n' for key, value in lua.items()) + '}\n',
    encoding='utf-8',
)
print(f'Generated {config / "wal.css"} and {cache / "hypr-colors.lua"}')
