import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// EPIC World: the size the app's text is drawn, a tile with a slider in the Settings list.
///
/// The value is a factor on the app's own text scale (epicTextScaleFactor, see app_theme.dart),
/// read by app.dart, so it changes every screen at once, Android and Windows alike. Each step
/// is saved as the thumb reaches it, so the page follows the slider while it is dragged; the
/// value is kept between launches in [Preferences.epicFontScale]. 1.0 is the size the app ships
/// with; the slider runs from 0.8 (a fifth smaller) to 1.4 (two fifths larger).
class FontSizeSection extends ConsumerWidget {
  const FontSizeSection({super.key});

  static const min = 0.8;
  static const max = 1.4;
  static const step = .1;
  static const defaultValue = 1.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final t = ref.watch(translationsProvider).requireValue.pages.settings.fontSize;
    final saved = ref.watch(Preferences.epicFontScale);
    final value = saved.clamp(min, max).toDouble();
    final percent = '${(value * 100).round()}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.format_size_rounded),
          title: Text(t.title),
          subtitle: Text(percent),
          trailing: value == defaultValue
              ? null
              : IconButton(
                  tooltip: t.reset,
                  icon: const Icon(Icons.restart_alt_rounded),
                  onPressed: () => ref.read(Preferences.epicFontScale.notifier).update(defaultValue),
                ),
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: ((max - min) / step).round(),
          label: percent,
          onChanged: (v) {
            final next = double.parse(v.toStringAsFixed(1));
            if (next == saved) return;
            ref.read(Preferences.epicFontScale.notifier).update(next);
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(t.small, style: theme.textTheme.bodySmall),
              Text(t.large, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
