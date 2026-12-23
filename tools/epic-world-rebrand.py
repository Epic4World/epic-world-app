import re, json, os, math

REPORT = []
def note(msg): REPORT.append(msg)

# a single backslash, spelled without a source-level escape (the Makefile's line continuation)
BS = chr(92)

def edit_exact(rel, pairs):
    src = open(rel, encoding='utf-8').read()
    for old, new, want in pairs:
        n = src.count(old)
        if n == 0:
            note(f"{rel}: already applied ({old[:50]!r})")
            continue
        assert n == want, f"{rel}: found {n}, wanted {want}, for {old[:70]!r}"
        src = src.replace(old, new)
    open(rel, 'w', encoding='utf-8').write(src)
    note(f"edited {rel} ({len(pairs)} replacements)")

def edit_re(rel, pairs):
    src = open(rel, encoding='utf-8').read()
    for pat, new, want in pairs:
        src, n = re.subn(pat, new, src, flags=re.M)
        if n == 0 and want is not None:
            note(f"{rel}: already applied ({pat[:40]!r})")
            continue
        note(f"{rel}: regex {pat[:40]!r} -> {n} matches")
        if want is not None:
            assert n == want, f"{rel}: regex {pat!r} matched {n}, wanted {want}"
    open(rel, 'w', encoding='utf-8').write(src)
    note(f"edited {rel} ({len(pairs)} regex)")


# ---------------------------------------------------------------- globe mark: shared path data
CX = CY = 32.0
K = 4/3 * (math.sqrt(2) - 1)          # 0.5522847498, the circle-from-cubics constant

def f(v): return f"{round(v, 4):.4f}".rstrip('0').rstrip('.') if abs(v) > 1e-9 else "0"

def circle(cx, cy, r):
    k = K * r
    return ("M{cx1},{cy} C{cx1},{cyk} {cxk},{cy2} {cx},{cy2} C{cxk2},{cy2} {cx2},{cyk} {cx2},{cy} "
            "C{cx2},{cyk2} {cxk2},{cy1} {cx},{cy1} C{cxk},{cy1} {cx1},{cyk2} {cx1},{cy} Z").format(
        cx1=f(cx+r), cx=f(cx), cx2=f(cx-r), cxk=f(cx+k), cxk2=f(cx-k),
        cy=f(cy), cy1=f(cy-r), cy2=f(cy+r), cyk=f(cy+k), cyk2=f(cy-k))
def ellipse(cx, cy, rx, ry):
    kx, ky = K*rx, K*ry
    return ("M{cxr},{cy} C{cxr},{cyk} {cxkx},{cyr} {cx},{cyr} C{cxkx2},{cyr} {cxl},{cyk} {cxl},{cy} "
            "C{cxl},{cyk2} {cxkx2},{cyl} {cx},{cyl} C{cxkx},{cyl} {cxr},{cyk2} {cxr},{cy} Z").format(
        cxr=f(cx+rx), cx=f(cx), cxl=f(cx-rx), cxkx=f(cx+kx), cxkx2=f(cx-kx),
        cy=f(cy), cyr=f(cy+ry), cyl=f(cy-ry), cyk=f(cy+ky), cyk2=f(cy-ky))

RING_OUT, RING_IN = 29.5, 22.0                    # the globe's outline ring
MER_OUT, MER_IN = (12.0, 29.5), (7.5, 25.0)       # the meridian ellipse, outer and inner
EQ = (3.0, 61.0, 30.0, 34.0)                      # the equator band: x1, x2, y1, y2

globe_ring = circle(CX, CY, RING_OUT) + circle(CX, CY, RING_IN)
globe_meridian = ellipse(CX, CY, *MER_OUT) + ellipse(CX, CY, *MER_IN)
globe_equator = f"M{f(EQ[0])},{f(EQ[2])} L{f(EQ[1])},{f(EQ[2])} L{f(EQ[1])},{f(EQ[3])} L{f(EQ[0])},{f(EQ[3])} Z"
GLOBE = globe_ring + globe_meridian + globe_equator   # one evenodd path: the whole mark, 64 x 64


# ---------------------------------------------------------------- 1. branding: text and config
edit_exact('lib/core/model/constants.dart', [
    ('static const appName = "Hiddify";', 'static const appName = "EPIC World";', 1),
])
edit_exact('android/app/build.gradle', [
    ('applicationId "app.hiddify.com"', 'applicationId "world.epic.app"', 1),
])
edit_exact('android/app/src/main/res/xml/shortcuts.xml', [
    ('android:targetPackage="app.hiddify.com"', 'android:targetPackage="world.epic.app"', 3),
])
edit_exact('android/app/src/main/res/values/colors.xml', [
    ('<color name="splash_background">#FBF8FF</color>', '<color name="splash_background">#F5F2FF</color>', 1),
])
edit_exact('android/app/src/main/res/values/ic_launcher_background.xml', [
    ('<color name="ic_launcher_background">#F0F3FA</color>', '<color name="ic_launcher_background">#E9E4FD</color>', 1),
])
edit_re('android/app/src/main/AndroidManifest.xml', [
    (r'android:label="Hiddify"', 'android:label="EPIC World"', None),
], )
note('manifest labels: ' + str(open('android/app/src/main/AndroidManifest.xml').read().count('android:label="EPIC World"')))

# the Android 12 splash icon and the adaptive-icon foreground: the globe, in the same 2048 frame the
# upstream "Hi" mark used (group scale .85, content box 795 wide at 645,608)
SC, OFF = 795.0 / 64.0, (645.0, 608.0)
def to2048(pathd):
    def cv(t):
        x, y = t.split(',')
        return f"{round(OFF[0] + float(x) * SC, 3):.3f},{round(OFF[1] + float(y) * SC, 3):.3f}"
    out = []
    for tok in re.findall(r'[MLCZ]|-?\d+(?:\.\d+)?,-?\d+(?:\.\d+)?', pathd):
        out.append(tok if tok in ('M', 'L', 'C', 'Z') else cv(tok))
    return ' '.join(out)

vec_tail = '''    <group>
      <clip-path
          android:pathData="M645,608h795v795h-795z"/>
      <path
          android:pathData="{globe_ring}"
          android:fillColor="#5B4BE8"
          android:fillType="evenOdd"/>
      <path
          android:pathData="{globe_meridian}"
          android:fillColor="#5B4BE8"
          android:fillType="evenOdd"/>
      <path
          android:pathData="{globe_equator}"
          android:fillColor="#5B4BE8"/>
    </group>
'''
VEC = '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="2048"
    android:viewportHeight="2048">
  <group android:scaleX="0.85"
      android:scaleY="0.85"
      android:translateX="153.6"
      android:translateY="153.6">
''' + vec_tail.format(
    globe_ring=to2048(globe_ring), globe_meridian=to2048(globe_meridian), globe_equator=to2048(globe_equator)
) + '''  </group>
</vector>
'''
for rel in ('android/app/src/main/res/drawable/android12splash.xml',
            'android/app/src/main/res/drawable/ic_launcher_foreground.xml'):
    open(rel, 'w', encoding='utf-8').write(VEC)
    note(f"wrote {rel} (globe vector)")

# logo.svg: the same globe, in the brand colour, 64 x 64 like upstream's
open('assets/images/logo.svg', 'w', encoding='utf-8').write(
'''<svg width="64" height="64" viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg">
<path fill-rule="evenodd" clip-rule="evenodd" d="''' + globe_ring.replace(',', ',').replace(' ', ' ') + '''" fill="#5B4BE8"/>
<path fill-rule="evenodd" clip-rule="evenodd" d="''' + globe_meridian + '''" fill="#5B4BE8"/>
<path d="''' + globe_equator + '''" fill="#FFFFFF"/>
</svg>
''')
note('wrote assets/images/logo.svg (globe)')

# ---------------------------------------------------------------- 2. Windows packaging and window
edit_exact('windows/CMakeLists.txt', [
    ('set(BINARY_NAME "Hiddify")', 'set(BINARY_NAME "EPICWorld")', 1),
    ('# Hiddify.exe, so it runs where the redistributable is missing or older. It must come from this',
     '# EPICWorld.exe, so it runs where the redistributable is missing or older. It must come from this', 1),
])
edit_exact('windows/runner/main.cpp', [
    ('L"Hiddify"', 'L"EPIC World"', 4),
    ('L"HiddifyMutex"', 'L"EPICWorldMutex"', 1),
    ('"Hiddify"', '"EPIC World"', 1),
])
edit_exact('windows/runner/opened_files.cpp', [
    ('L"Hiddify"', 'L"EPIC World"', 1),
    ('L"HiddifyMutex"', 'L"EPICWorldMutex"', 1),
])
edit_re('windows/runner/Runner.rc', [
    (r'VALUE "CompanyName", "Hiddify"', 'VALUE "CompanyName", "EPIC World"', 1),
    (r'VALUE "FileDescription", "Hiddify"', 'VALUE "FileDescription", "EPIC World"', 1),
    (r'VALUE "ProductName", "hiddify"', 'VALUE "ProductName", "EPIC World"', 1),
    (r'VALUE "InternalName", "hiddify"', 'VALUE "InternalName", "EPICWorld"', 1),
    (r'VALUE "OriginalFilename", "Hiddify.exe"', 'VALUE "OriginalFilename", "EPICWorld.exe"', 1),
    (r'"Copyright \(C\) 2023 Hiddify.com. All rights reserved."',
     '"Copyright (C) 2023 Hiddify.com. All rights reserved. EPIC World fork, GPL-3.0."', 1),
])
edit_exact('windows/launcher/main.cpp', [
    ('L"\\\\Hiddify.exe"', 'L"\\\\EPICWorld.exe"', 1),
    ('L"Hiddify could not be started:\\n"', 'L"EPIC World could not be started:\\n"', 1),
    ('L"Hiddify", MB_OK', 'L"EPIC World", MB_OK', 1),
    ("// The portable zip's Hiddify.exe: starts app\\Hiddify.exe beside it and passes its arguments on.",
     "// The portable zip's EPICWorld.exe: starts app\\EPICWorld.exe beside it and passes its arguments on.", 1),
    ('//   Hiddify\\Hiddify.exe   this launcher', '//   EPICWorld\\EPICWorld.exe   this launcher', 1),
    ('//   Hiddify\\app\\          the whole release; a new release replaces this folder',
     '//   EPICWorld\\app\\          the whole release; a new release replaces this folder', 1),
    ('//   Hiddify\\data\\         the settings and profiles, made on the first run (see portableDataPath',
     '//   EPICWorld\\data\\         the settings and profiles, made on the first run (see portableDataPath', 1),
])
edit_exact('windows/launcher/CMakeLists.txt', [
    ('# windows-zip-release target copies it into the zip as Hiddify.exe.',
     '# windows-zip-release target copies it into the zip as EPICWorld.exe.', 1),
    ('OUTPUT_NAME "HiddifyPortableLauncher"', 'OUTPUT_NAME "EPICWorldPortableLauncher"', 1),
])
edit_exact('windows/packaging/exe/make_config.yaml', [
    ('app_id: 6L903538-42B1-4596-G479-BJ779F21A65D', 'app_id: 8F5C1E24-3B7D-4E91-A6C2-9D0F7B5A3E18', 1),
    ('publisher_name: Hiddify', 'publisher_name: EPIC World', 1),
    ('display_name: Hiddify', 'display_name: EPIC World', 1),
    ('install_dir_name: "{autopf64}\\\\Hiddify"', 'install_dir_name: "{autopf64}\\\\EPIC World"', 1),
])
edit_re('windows/packaging/exe/inno_setup.sas', [
    (r'Hiddify.Profile', 'EPICWorld.Profile', 6),
    (r'"Hiddify profile"', '"EPIC World profile"', 1),
    (r'#define HiddifyLanguagesDir', '#define EpicWorldLanguagesDir', 1),
    (r'\{#HiddifyLanguagesDir\}', '{#EpicWorldLanguagesDir}', 2),
    (r'\{userappdata\}\\Hiddify', r'{userappdata\\EPIC World', 1),
])
edit_re('windows/scripts/signpath_tree.ps1', [
    (r'HiddifyPortableLauncher\.exe', 'EPICWorldPortableLauncher.exe', 1),
])
edit_exact('windows/scripts/sign_windows_artifacts.ps1', [
    ("[string]$Description = 'Hiddify',", "[string]$Description = 'EPIC World',", 1),
])
edit_exact('windows/scripts/configure_windows_signing.ps1', [
    ('-Description Hiddify', "-Description 'EPIC World'", 1),
])
# the portable zip recipe in the Makefile (names must match the launcher and the exe)
edit_exact('Makefile', [
    ('WINDOWS_PORTABLE_LAUNCHER=build/windows/x64/launcher/Release/HiddifyPortableLauncher.exe',
     'WINDOWS_PORTABLE_LAUNCHER=build/windows/x64/launcher/Release/EPICWorldPortableLauncher.exe', 1),
    ('mkdir -p Hiddify/app; ' + BS, 'mkdir -p EPICWorld/app; ' + BS, 1),
    ('unzip -q "$$ZIP_FILE" -d Hiddify/app/; ' + BS, 'unzip -q "$$ZIP_FILE" -d EPICWorld/app/; ' + BS, 1),
    ('cp "$$LAUNCHER" Hiddify/Hiddify.exe; ' + BS, 'cp "$$LAUNCHER" EPICWorld/EPICWorld.exe; ' + BS, 1),
    ('7z a -tzip -bso0 -bsp0 "$$FILE_NAME.zip" Hiddify; ' + BS, '7z a -tzip -bso0 -bsp0 "$$FILE_NAME.zip" EPICWorld; ' + BS, 1),
    ("Compress-Archive -Path Hiddify -DestinationPath '$$FILE_NAME.zip' -Force; " + BS,
     "Compress-Archive -Path EPICWorld -DestinationPath '$$FILE_NAME.zip' -Force; " + BS, 1),
    ('rm -rf Hiddify; ' + BS, 'rm -rf EPICWorld; ' + BS, 1),
    ('# The portable zip unpacks to Hiddify\\Hiddify.exe (windows/launcher) and Hiddify\\app\\ (the',
     '# The portable zip unpacks to EPICWorld\\EPICWorld.exe (windows/launcher) and EPICWorld\\app\\ (the', 1),
    ('# Release tree); the app keeps its data in Hiddify\\data, so a new release replaces only app\\.',
     '# Release tree); the app keeps its data in EPICWorld\\data, so a new release replaces only app\\.', 1),
])

# ---------------------------------------------------------------- 3. the mark inside the app
new_logo_class = '''abstract final class _HiLogo {
  /// The globe: the outline ring, the meridian ellipse and the equator band. The class name is kept
  /// from upstream (the "Hi" mark it used to hold) so nothing else in the painter has to change.
  static final dot = _svgPath(
    '%s',
  );

  static final h = _svgPath(
    '%s',
  )..fillType = PathFillType.evenOdd;

  static final stem = _svgPath(
    '%s',
  )..fillType = PathFillType.evenOdd;

  static final all = Path.combine(PathOperation.union, Path.combine(PathOperation.union, h, stem), dot);

  static Path pathOf(int part) => part < 2 ? h : (part == 2 ? stem : dot);

  /// The two halves of the ring are cut at the mark's centre line so they meet without a seam.
  static Rect clipOf(int part) => switch (part) {
    0 => const Rect.fromLTRB(-2, -2, 32, 66),
    1 => const Rect.fromLTRB(32, -2, 66, 66),
    _ => const Rect.fromLTRB(-2, -2, 66, 66),
  };

  static const tops = [2.5, 2.5, 2.5, 30.0];
  static const bottoms = [61.5, 61.5, 61.5, 34.0];
  static const centersX = [16.0, 48.0, 32.0, 32.0];

  /// The signal bar each part belongs to: the meridian and the equator are the third.
  static const bar = [0, 1, 2, 2];

  /// The order the parts light up in: the equator just after the meridian.
  static const rank = [0.0, 1.0, 2.0, 2.6];
}''' % (globe_equator, globe_ring, globe_meridian)

src = open('lib/features/home/widget/eclipse_button_painter.dart', encoding='utf-8').read()
src, n = re.subn(r'abstract final class _HiLogo \{.*?static const rank = \[0\.0, 1\.0, 2\.0, 2\.6\];\n\}',
                 new_logo_class.replace('\\', '\\\\'), src, flags=re.S)
assert n == 1, f"painter class: {n} matches"
src = src.replace(
 '// The Hi logo, from assets/images/logo.svg, in its 64 × 64 units, in four parts: the short bar with\n'
 '// the crossbar, the tall bar, the stem and the dot',
 '// The EPIC World globe, drawn from assets/images/logo.svg, in its 64 × 64 units, in four parts: the\n'
 '// ring (drawn as its two halves), the meridian ellipse and the equator band')
src = src.replace('// the H stays one piece: its crossbar fades from the short bar\'s shade into the tall bar\'s',
                  '// the ring stays one piece: its left half fades into the right half\'s shade')
src = src.replace('Paint()..shader = ui.Gradient.linear(const Offset(16.84, 0), const Offset(23.58, 0), [shade[0], shade[1]]),',
                  'Paint()..shader = ui.Gradient.linear(const Offset(2.5, 0), const Offset(32, 0), [shade[0], shade[1]]),')
src = src.replace('// not antialiased, so the two halves of the H meet without a seam',
                  '// not antialiased, so the two halves of the ring meet without a seam')
open('lib/features/home/widget/eclipse_button_painter.dart', 'w', encoding='utf-8').write(src)
note('edited eclipse_button_painter.dart (globe mark)')

edit_exact('lib/features/proxy/widget/proxy_tile.dart', [
    ("  // where the logo's columns split, as parts of its width (assets/images/logo.svg, 64 wide)",
     "  // three bands of the logo's width, lit one after another (assets/images/logo.svg, 64 wide)", 1),
])

# the phone-import page draws the mark in its own HTML
src = open('lib/features/profile/add/phone_import/phone_import_page.dart', encoding='utf-8').read()
src, n = re.subn(r"final _logo = \[.*?\]\.join\(\);", '''final _logo = [
  '<svg viewBox="0 0 64 64" aria-hidden="true">',
  '<path fill-rule="evenodd" d="%s"/>',
  '<path fill-rule="evenodd" d="%s"/>',
  '<path d="%s"/>',
  '</svg>',
].join();''' % (globe_ring, globe_meridian, globe_equator), src, flags=re.S)
assert n == 1, f"phone import logo: {n}"
src = src.replace('/// The Hiddify mark (assets/images/logo.svg), in white for its tile.',
                  '/// The EPIC World globe (assets/images/logo.svg), in white for its tile.')
src = src.replace('<span class="word">Hiddify</span>', '<span class="word">EPIC World</span>')
src = src.replace('/// The page a phone opens: the Hiddify mark, then a guide of four steps, the third holding the',
                  '/// The page a phone opens: the EPIC World mark, then a guide of four steps, the third holding the')
# the tile's svg needs a white fill and the even-odd rule on the ring
src = src.replace("'<svg viewBox=\"0 0 64 64\" aria-hidden=\"true\">',", "'<svg viewBox=\"0 0 64 64\" aria-hidden=\"true\" fill=\"#fff\">',")
open('lib/features/profile/add/phone_import/phone_import_page.dart', 'w', encoding='utf-8').write(src)
note('edited phone_import_page.dart (mark + word)')

# ---------------------------------------------------------------- 4. fewer screens, bigger targets
edit_exact('lib/core/router/adaptive_layout/my_adaptive_layout.dart', [
    ("""    ShellRouteAction(Icons.power_settings_new_rounded, t.pages.home.title),
    if (showProfilesAction && !isMobileBreakpoint) ShellRouteAction(Icons.view_list_rounded, t.pages.profiles.title),
    if (!isMobileBreakpoint) ShellRouteAction(Icons.swap_vert_rounded, t.pages.connections.title),
    ShellRouteAction(Icons.settings_rounded, t.pages.settings.title),
    if (!isMobileBreakpoint) ShellRouteAction(Icons.description_rounded, t.pages.logs.title),
    if (!isMobileBreakpoint) ShellRouteAction(Icons.info_rounded, t.pages.about.title),""",
     """    // EPIC World: three destinations, no more (connections, logs and about are kept out of the
    // navigation for beginners; their routes and pages still exist).
    ShellRouteAction(Icons.power_settings_new_rounded, t.pages.home.title),
    if (showProfilesAction && !isMobileBreakpoint) ShellRouteAction(Icons.view_list_rounded, t.pages.profiles.title),
    ShellRouteAction(Icons.settings_rounded, t.pages.settings.title),""", 1),
])
edit_exact('lib/features/home/widget/home_page.dart', [
    ("""          // wider than a phone, the side menu has it
          if (ref.watch(serviceRunningProvider) && (ref.watch(isMobileBreakpointProvider) ?? true))
            IconButton(
              tooltip: t.pages.connections.title,
              icon: const Icon(Icons.swap_vert_rounded),
              onPressed: () => context.goNamed('connections'),
            ),
          IconButton(
            tooltip: t.pages.leakTest.title,
            icon: const Icon(Icons.water_drop_outlined),
            onPressed: () => context.goNamed('leakTest'),
          ),
""",
     """          // EPIC World: one action in the bar, adding a profile. Connections and the leak test
          // (advanced for a beginner) no longer have a button here.
""", 1),
])
edit_exact('lib/features/settings/overview/settings_page.dart', [
    ("""          const ChainSection(),
          const KillSwitchSection(),
""", "", 1),
    ("""          SettingsSection(
            title: t.pages.settings.routing.title,
            icon: Icons.route_rounded,
            namedLocation: context.namedLocation('routingOptions'),
          ),
          SettingsSection(
            title: t.pages.settings.dns.title,
            icon: Icons.dns_rounded,
            namedLocation: context.namedLocation('dnsOptions'),
          ),
          SettingsSection(
            title: t.pages.settings.inbound.title,
            icon: Icons.input_rounded,
            namedLocation: context.namedLocation('inboundOptions'),
          ),
          SettingsSection(
            title: t.pages.settings.tlsTricks.title,
            icon: Icons.content_cut_rounded,
            namedLocation: context.namedLocation('tlsTricks'),
          ),
          SettingsSection(
            title: t.pages.settings.advanced.title,
            icon: Icons.construction_rounded,
            subtitle: Text(t.pages.settings.advanced.subtitle),
            namedLocation: context.namedLocation('advanced'),
          ),
""", "", 1),
])
edit_exact('lib/features/home/widget/connection_button.dart', [
    ('  static const _size = 148.0;', '  static const _size = 172.0;   // EPIC World: a bigger main button', 1),
    ('AnimatedText(label, style: theme.textTheme.titleMedium)',
     'AnimatedText(label, style: theme.textTheme.titleMedium?.copyWith(fontSize: 20, fontWeight: FontWeight.w600))', 1),
])
edit_exact('lib/core/theme/app_theme.dart', [
    ("""      fontFamilyFallback: fontFamilyFallback,
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }

  ThemeData darkTheme(ColorScheme? darkColorScheme) {""",
     """      fontFamilyFallback: fontFamilyFallback,
      // EPIC World: roomier controls, for a bigger tap target everywhere (buttons, tiles, boxes).
      visualDensity: VisualDensity.comfortable,
      listTileTheme: const ListTileThemeData(minVerticalPadding: 14, visualDensity: VisualDensity.comfortable),
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }

  ThemeData darkTheme(ColorScheme? darkColorScheme) {""", 1),
    ("""      fontFamilyFallback: fontFamilyFallback,
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }

  CupertinoThemeData cupertinoThemeData(""",
     """      fontFamilyFallback: fontFamilyFallback,
      visualDensity: VisualDensity.comfortable,
      listTileTheme: const ListTileThemeData(minVerticalPadding: 14, visualDensity: VisualDensity.comfortable),
      extensions: const <ThemeExtension<dynamic>>{ConnectionButtonTheme.light},
    );
  }

  CupertinoThemeData cupertinoThemeData(""", 1),
])

# ---------------------------------------------------------------- 5. description, translations
src = open('pubspec.yaml', encoding='utf-8').read()
src, n = re.subn(r'(?m)^description: .*$', 'description: "EPIC World - a simple one-tap VPN for everyone (fair fork of Hiddify, GPL-3.0)"', src)
assert n == 1, f"pubspec description: {n}"
open('pubspec.yaml', 'w', encoding='utf-8').write(src)
note('edited pubspec.yaml description')

URLY = ('github.com', 'hiddify.com', 't.me', 'hiddify-core', 'f-droid', 'F-Droid', 'hiddify.app', 'http')
TR_GUARD = re.compile(r'Hiddify(?![A-Za-z0-9_.\-])')

LOCALES = sorted(f for f in os.listdir('assets/translations') if f.endswith('.i18n.json'))
titles = 0
for name in LOCALES:
    p = 'assets/translations/' + name
    s = open(p, encoding='utf-8').read()
    s, n = re.subn(r'"appTitle": "[^"]*"', '"appTitle": "EPIC World"', s)
    assert n == 1, f"{p}: appTitle {n}"
    titles += 1
    if name in ('en.i18n.json', 'fa.i18n.json'):
        lines = s.split('\n')
        for i, line in enumerate(lines):
            if any(u in line for u in URLY):
                continue
            new = TR_GUARD.sub('EPIC World', line)
            if name == 'fa.i18n.json':
                new = new.replace('هیدیفای', 'EPIC World')
            if new != line:
                lines[i] = new
        s = '\n'.join(lines)
    open(p, 'w', encoding='utf-8').write(s)
note(f'appTitle set in {titles} locale files; en/fa brand strings replaced')

print('\n'.join(REPORT))


# ---------------------------------------------------------------- 6. Windows packaging: stay unsigned without signing material
# `make` runs windows/scripts/sign_release_tree.sh as its fastforge pre-hook. Without any
# signing material that hook used to abort sign_windows_artifacts.ps1 ("No signing backend
# configured") and Inno Setup and the portable zip stopped. Leave the Release tree unsigned
# instead, so an unsigned Setup.exe can still be produced.
HOOK = 'windows/scripts/sign_release_tree.sh'
src = open(HOOK, encoding='utf-8').read()
if 'No signing material configured' not in src:
    anchor = 'set -e\n'
    assert src.count(anchor) == 1, HOOK + ': anchor count'
    block = ('if [ -z "$WINDOWS_SIGN_PFX" ] && [ -z "$WINDOWS_SIGNING_PASSWORD" ] '
             '&& [ -z "$AZURE_SIGNING_ENDPOINT" ]; then\n'
             '  echo "EPIC World: no signing material configured, leaving the Release tree unsigned"\n'
             '  exit 0\n'
             'fi\n')
    open(HOOK, 'w', encoding='utf-8').write(src.replace(anchor, anchor + block))
    note('patched ' + HOOK + ' (build stays unsigned when no signing material is configured)')
