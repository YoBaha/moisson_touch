import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';   // ← was collection_screen.dart

SupabaseClient get supabase => Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
  );

  runApp(const MoissonApp());
}

// ── Colors ────────────────────────────────────────────────────────────────────
class C {
  static const parchment      = Color(0xFFF3E6C6);
  static const parchmentDark  = Color(0xFFE7D3A8);
  static const parchmentBorder= Color(0xFFD4C19A);
  static const darkBg         = Color(0xFF1E1A16);
  static const darkCard       = Color(0xFF2A241E);
  static const gold           = Color(0xFFD4AF37);
  static const goldDark       = Color(0xFFC89B2C);
  static const goldLight      = Color(0xFFF2D57E);
  static const blue           = Color(0xFF3A6EA5);
  static const success        = Color(0xFF4CAF50);
  static const danger         = Color(0xFFC94A3F);
  static const textPrimary    = Color(0xFF2B2B2B);
  static const textSecondary  = Color(0xFF6E6A61);
  static const textOnDark     = Color(0xFFD4C19A);
}

// ── Theme ─────────────────────────────────────────────────────────────────────
ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: C.parchment,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.gold,
      primary: C.gold,
      secondary: C.blue,
      error: C.danger,
      surface: C.parchmentDark,
    ),
    textTheme: GoogleFonts.latoTextTheme(base.textTheme).copyWith(
      displayLarge: GoogleFonts.cinzelDecorative(
          color: C.textPrimary, fontWeight: FontWeight.w700, fontSize: 26),
      titleLarge: GoogleFonts.cinzelDecorative(
          color: C.textPrimary, fontWeight: FontWeight.w600, fontSize: 16),
      titleMedium: GoogleFonts.cinzel(
          color: C.textPrimary, fontWeight: FontWeight.w600, fontSize: 14),
    ),
    cardTheme: CardThemeData(
      color: C.parchmentDark,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: C.parchmentBorder, width: 1.5),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: C.darkBg,
      foregroundColor: C.goldLight,
      elevation: 0,
      titleTextStyle: GoogleFonts.cinzelDecorative(
          color: C.goldLight, fontSize: 17, fontWeight: FontWeight.w700),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: C.gold,
        foregroundColor: C.textPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: GoogleFonts.lato(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.parchmentDark,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: C.parchmentBorder)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: C.parchmentBorder)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: C.gold, width: 2)),
      labelStyle: GoogleFonts.lato(color: C.textSecondary, fontSize: 14),
      hintStyle:  GoogleFonts.lato(color: C.textSecondary, fontSize: 14),
    ),
  );
}

// ── App root ──────────────────────────────────────────────────────────────────
class MoissonApp extends StatelessWidget {
  const MoissonApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Moisson Touch',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: supabase.auth.currentSession != null
          ? const MainShell()     // ← was CollectionScreen
          : const AuthScreen(),
    );
  }
}