import 'package:flutter/material.dart';

/// CampusLink v2.0 brand palette.
///
/// Core identity: Dark Navy surfaces with Electric Purple and Royal Blue
/// accents. Semantic colors are tuned for both dark and light themes.
abstract final class CampusColors {
  // Brand.
  static const Color darkNavy = Color(0xFF0B1020);
  static const Color navy900 = Color(0xFF070B18);
  static const Color navy800 = Color(0xFF111A33);
  static const Color navy700 = Color(0xFF1B2542);
  static const Color navy600 = Color(0xFF253252);

  static const Color electricPurple = Color(0xFF7C3AED);
  static const Color electricPurpleDark = Color(0xFF5B21B6);
  static const Color electricPurpleLight = Color(0xFFA78BFA);

  static const Color royalBlue = Color(0xFF2563EB);
  static const Color royalBlueLight = Color(0xFF60A5FA);

  // Semantic.
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF38BDF8);

  // Light-theme neutrals.
  static const Color cloud = Color(0xFFF6F7FB);
  static const Color mist = Color(0xFFEEF2FF);
  static const Color slate = Color(0xFF64748B);
  static const Color ink = Color(0xFF111827);
  static const Color white = Color(0xFFFFFFFF);
}
