#!/usr/bin/env python3
"""EPIC World: put back the closing brace of {userappdata} in the Inno Setup script.

tools/epic-world-rebrand.py rewrites `{userappdata}\\Hiddify` in windows/packaging/exe/inno_setup.sas
with a replacement that drops the `}` after `userappdata`. ISCC then stops with:

    Error ...: A "}" is missing at the end of the constant "userappdata\EPIC World".

The installer cannot be compiled from that script, so this runs right after the rebrand (in the
Windows job) and restores the brace: level="{userappdata}\\EPIC World", as upstream had it.
Run from the repository root:

    python tools/epic-world-windows-fix.py
"""
import sys

PATH = 'windows/packaging/exe/inno_setup.sas'
BROKEN = 'Name: "{userappdata\\EPIC World"'
FIXED = 'Name: "{userappdata}\\EPIC World"'


def main():
    text = open(PATH, encoding='utf-8').read()
    if FIXED in text:
        print(f'{PATH}: already correct')
        return 0
    if BROKEN not in text:
        print(f'{PATH}: neither the broken nor the fixed line was found', file=sys.stderr)
        return 1
    open(PATH, 'w', encoding='utf-8').write(text.replace(BROKEN, FIXED, 1))
    print(f'{PATH}: restored the closing brace of {{userappdata}}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
