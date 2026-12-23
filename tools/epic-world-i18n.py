#!/usr/bin/env python3
"""EPIC World: rename the app's own brand inside the translation files.

Run from the repository root (after tools/epic-world-rebrand.py):

    python3 tools/epic-world-i18n.py

It sets the visible app name (the `appTitle` value in every locale) and replaces the app brand
inside translation *values*. It never renames a translation *key*, and it leaves URLs, upstream
links and upstream component names (HiddifyCli, hiddify.com, hiddify-core, ...) untouched, so
attribution and upstream links survive the rebrand. The Persian app name is handled as well.
"""
import glob
import json
import re
import sys

BRAND = 'EPIC World'
FA_BRAND = 'هیدیفای'

# a brand token glued straight onto more name characters is an upstream identifier or domain
# (HiddifyCli, hiddify.com, ...), not prose about this app: keep it exactly as upstream wrote it.
# A dash or a dot after the name is ordinary prose ("Hiddify-Absturzbericht", "Hiddify."), so it is
# renamed like everything else.
GUARD = re.compile(r'Hiddify(?![A-Za-z0-9_])')
FA = re.compile(FA_BRAND)
URLY = re.compile(r'https?://[^\s"\\]+|(?:github|hiddify)\.com[^\s"\\]*|t\.me[^\s"\\]*|hiddify-core[^\s"\\]*')
LITERAL = re.compile(r'"(?:\\.|[^"\\])*"')
KEYISH = re.compile(r'\s*:')
APPTITLE = re.compile(r'"appTitle"\s*:\s*"(?:\\.|[^"\\])*"')


def rebrand_value(lit):
    """Replace the brand inside one JSON string literal, leaving its URLs alone."""
    spans = [m.span() for m in URLY.finditer(lit)]

    def keep(a, b):
        return any(s1 <= a < s2 or s1 < b <= s2 for s1, s2 in spans)

    def repl(m):
        return m.group(0) if keep(*m.span()) else BRAND

    lit = GUARD.sub(repl, lit)
    return FA.sub(repl, lit)


def rebrand_line_literal(lit, is_key):
    if is_key:
        # undo the line-based pass of tools/epic-world-rebrand.py, which renamed the keys
        # sendHiddify / sendHiddifyMsg together with the line they sit on
        return lit.replace(BRAND, 'Hiddify')
    return rebrand_value(lit)


def rebrand_file(path):
    text = open(path, encoding='utf-8').read()
    text, n = APPTITLE.subn('"appTitle": "%s"' % BRAND, text)
    if n != 1:
        raise SystemExit(f"{path}: expected one appTitle, found {n}")

    out, pos = [], 0
    for m in LITERAL.finditer(text):
        out.append(text[pos:m.start()])
        out.append(rebrand_line_literal(m.group(0), bool(KEYISH.match(text[m.end():]))))
        pos = m.end()
    out.append(text[pos:])
    return ''.join(out)


def main():
    changed = 0
    for path in sorted(glob.glob('assets/translations/*.i18n.json')):
        old = open(path, encoding='utf-8').read()
        new = rebrand_file(path)
        json.loads(new)  # never write a file that no longer parses
        if new != old:
            open(path, 'w', encoding='utf-8').write(new)
            changed += 1
    print(f"rebranded {changed} translation files (appTitle + brand strings)")
    return 0


if __name__ == '__main__':
    sys.exit(main())
