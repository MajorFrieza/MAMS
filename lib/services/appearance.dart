import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/mams_theme.dart';

/// Light or dark mode. Follows the phone until the person picks one, and
/// remembers their pick on this device.
class Appearance {
  Appearance._();

  static const _key = 'theme_mode';

  /// What the person chose: system, light or dark.
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.system);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = switch (prefs.getString(_key)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      // Storage blocked (e.g. a private browser window): follow the phone.
    }
  }

  /// Whether the dark palette applies, given the phone's own setting.
  static bool isDark(Brightness platform) => switch (mode.value) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system => platform == Brightness.dark,
  };

  /// Switches to the opposite of what is showing now and remembers it.
  static Future<void> toggle() async {
    final next = MamsColors.dark ? ThemeMode.light : ThemeMode.dark;
    mode.value = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, next.name);
    } catch (_) {
      // Not saved; it still applies until the app closes.
    }
  }
}
