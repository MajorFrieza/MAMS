import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'firebase_options.dart';
import 'theme/mams_theme.dart';
import 'screens/login_screen.dart';
import 'screens/staff/staff_home_screen.dart';
import 'screens/admin/admin_home_screen.dart';
import 'services/appearance.dart';
import 'services/language.dart';
import 'services/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts ship in assets/fonts, so the app never downloads them at runtime.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    for (final font in ['Manrope', 'SpaceGrotesk']) {
      final text = await rootBundle.loadString('assets/fonts/OFL-$font.txt');
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await Appearance.load();
  await Language.load();
  runApp(const MAMSApp());
}

class MAMSApp extends StatefulWidget {
  const MAMSApp({super.key});

  @override
  State<MAMSApp> createState() => _MAMSAppState();
}

class _MAMSAppState extends State<MAMSApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Appearance.mode.addListener(_applyAppearance);
    Language.current.addListener(_rebuildEverything);
    MamsColors.dark = Appearance.isDark(_platformBrightness);
  }

  @override
  void dispose() {
    Appearance.mode.removeListener(_applyAppearance);
    Language.current.removeListener(_rebuildEverything);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Brightness get _platformBrightness => WidgetsBinding.instance.platformDispatcher.platformBrightness;

  @override
  void didChangePlatformBrightness() => _applyAppearance();

  void _applyAppearance() {
    final dark = Appearance.isDark(_platformBrightness);
    if (dark == MamsColors.dark) return;
    MamsColors.dark = dark;
    _rebuildEverything();
  }

  /// Screens read [MamsColors] and [tr] directly, and many are const, so a
  /// theme or language change alone wouldn't repaint them: rebuild every
  /// widget, keeping its state.
  void _rebuildEverything() {
    setState(() {});
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MAMS',
      theme: mamsTheme(),
      // Translates Flutter's own parts, such as the date and time pickers.
      locale: Locale(Language.current.value.code),
      supportedLocales: [for (final l in AppLanguage.values) Locale(l.code)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      initialRoute: '/',
      routes: {
        '/': (context) => const LoginScreen(),
        '/staffHome': (context) => const RoleGate(role: 'staff', child: StaffHomeScreen()),
        '/adminHome': (context) => const RoleGate(role: 'admin', child: AdminHomeScreen()),
      },
    );
  }
}
