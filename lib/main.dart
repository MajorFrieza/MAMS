import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'firebase_options.dart';
import 'theme/mams_theme.dart';
import 'screens/login_screen.dart';
import 'screens/staff/staff_home_screen.dart';
import 'screens/admin/admin_home_screen.dart';
import 'screens/admin/admin_leave_screen.dart';
import 'screens/admin/admin_profile_screen.dart';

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
  runApp(const MAMSApp());
}

class MAMSApp extends StatelessWidget {
  const MAMSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MAMS',
      theme: mamsTheme(),
      debugShowCheckedModeBanner: false,
      initialRoute: '/',
      routes: {
        '/': (context) => const LoginScreen(),
        '/staffHome': (context) => const StaffHomeScreen(),
        '/adminHome': (context) => const AdminHomeScreen(),
        '/adminLeave': (context) => const AdminLeaveScreen(),
        '/adminProfile': (context) => const AdminProfileScreen(),
      },
    );
  }
}
