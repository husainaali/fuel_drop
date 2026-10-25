import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens from the Fuel Drop handoff (design/screens/*.dc.html).
class FD {
  static const navy = Color(0xFF1F2A44);
  static const paper = Color(0xFFF3EFE6);
  static const card = Color(0xFFFBF9F4);
  static const sand = Color(0xFFE7E1D3);
  static const line = Color(0xFFD9D3C5);
  static const amber = Color(0xFFE9A23B);
  static const teal = Color(0xFF2E6B66);
  static const tealSoft = Color(0xFFCFE1DE);
  static const red = Color(0xFFB4432F);
  static const muted = Color(0xFF4A5468);
  static const grey = Color(0xFF8A93A6);
  static const brown = Color(0xFF8A5A12);
  static const onNavyMuted = Color(0xFFC9C3B5);
  static const navyBorder = Color(0xFF6B7896);

  // Driver app (dark)
  static const night = Color(0xFF141C2F);
  static const nightLine = Color(0xFF4A5878);
  static const nightDivider = Color(0xFF33405F);
  static const nightTrack = Color(0xFF26324F);
  static const nightMuted = Color(0xFFB9B4A8);
  static const mint = Color(0xFF9FE0C8);
  static const sky = Color(0xFF9FB8E0);

  static TextStyle serif(double size, {Color? color, FontWeight weight = FontWeight.w700, double? height}) =>
      GoogleFonts.fraunces(fontSize: size, color: color, fontWeight: weight, height: height);

  static TextStyle ui(double size, {Color? color, FontWeight weight = FontWeight.w500, double? height}) =>
      GoogleFonts.manrope(fontSize: size, color: color, fontWeight: weight, height: height);

  static TextStyle mono(double size, {Color? color, FontWeight weight = FontWeight.w500, double? letterSpacing}) =>
      GoogleFonts.jetBrainsMono(fontSize: size, color: color, fontWeight: weight, letterSpacing: letterSpacing);

  /// Small uppercase mono section label ("ASSETS TO FILL").
  static TextStyle label({Color color = muted}) => mono(11, color: color, letterSpacing: 1.5);

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: navy, primary: navy, secondary: amber, surface: paper),
      scaffoldBackgroundColor: paper,
    );
    return base.copyWith(
      textTheme: GoogleFonts.manropeTextTheme(base.textTheme).apply(bodyColor: navy, displayColor: navy),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: navy),
    );
  }
}

const fuelTypes = ['jayyid91', 'mumtaz95', 'super98', 'diesel'];

String fuelName(String id) => switch (id) {
      'jayyid91' => 'Jayyid 91',
      'mumtaz95' => 'Mumtaz 95',
      'super98' => 'Super 98',
      _ => 'Diesel',
    };

String fuelTag(String id) => fuelName(id).toUpperCase();
