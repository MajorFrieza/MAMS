import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strings_ms.dart';

enum AppLanguage {
  english('en', 'English'),
  malay('ms', 'Bahasa Melayu');

  const AppLanguage(this.code, this.label);

  final String code;

  /// The language's own name, so people can find theirs.
  final String label;
}

/// The language on screen. Follows the phone until the person picks one, and
/// remembers their pick on this device.
///
/// Only what is shown is translated. Values saved in the database ("Late",
/// "Annual Leave") stay in English, so everyone's records mean the same.
class Language {
  Language._();

  static const _key = 'language';

  static final current = ValueNotifier<AppLanguage>(AppLanguage.english);

  static bool get isMalay => current.value == AppLanguage.malay;

  /// The one the language button switches to.
  static AppLanguage get other => isMalay ? AppLanguage.english : AppLanguage.malay;

  static Future<void> load() async {
    String? saved;
    try {
      saved = (await SharedPreferences.getInstance()).getString(_key);
    } catch (_) {
      // Storage blocked (e.g. a private browser window): follow the phone.
    }
    final code = saved ?? PlatformDispatcher.instance.locale.languageCode;
    current.value = code == AppLanguage.malay.code ? AppLanguage.malay : AppLanguage.english;
  }

  static Future<void> toggle() async {
    current.value = other;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, current.value.code);
    } catch (_) {
      // Not saved; it still applies until the app closes.
    }
  }
}

/// [text] in the current language. Write it in English, with `{name}` where a
/// value from [args] goes. Text with no translation shows in English.
String tr(String text, [Map<String, Object> args = const {}]) {
  final shown = Language.isMalay ? (malayStrings[text] ?? text) : text;
  if (args.isEmpty) return shown;
  return shown.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => '${args[m[1]] ?? m[0]}');
}
