import 'package:hiddify/gen/fonts.gen.dart';
import 'package:hiddify/gen/translations.g.dart';

extension AppLocaleX on AppLocale {
  /// The same font for every language (Roboto's Latin and Shabnam's Persian in one font, see
  /// pubspec.yaml), so a line is as tall in English as in Persian. The flag font stays the theme's
  /// fallback and is never the first family matched.
  String? get preferredFontFamily => FontFamily.hiddify;

  String get localeName => switch (flutterLocale.toString()) {
    "en" => "English",
    "fa" => "فارسی",
    _ => "Unknown",
  };

  /// The country whose flag stands for the language in the language picker: for a language spoken
  /// in several countries, the one it comes from or is most spoken in. Persian has Iran's, which
  /// [IPCountryFlag] draws as plain green-white-red bands (EPIC World).
  String get flagCountryCode => switch (flutterLocale.toString()) {
    "en" => "gb",
    "fa" => "ir",
    _ => "",
  };
}
