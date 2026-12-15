import 'package:flutter/material.dart';

/// Seek Hunter-এর রঙের সংজ্ঞা — Claude Android অ্যাপের উষ্ণ দিন/রাত প্যালেট।
class AppColors {
  AppColors._();

  // ===== Dark theme (Claude Night Mode) =====
  static const Color darkBackground = Color(0xFF191918); // warm charcoal
  static const Color darkSurface = Color(0xFF242422); // elevated surface
  static const Color darkSurfaceHigh = Color(0xFF2C2C2A);
  static const Color darkBorder = Color(0xFF333330);

  // ===== Light theme (Claude Day Mode) =====
  static const Color lightBackground = Color(0xFFFAF9F5); // warm off-white
  static const Color lightSurface = Color(0xFFFFFFFF); // pure white cards
  static const Color lightSurfaceHigh = Color(0xFFF0EFEA);
  static const Color lightBorder = Color(0xFFE5E4DF);

  // ===== Claude accent =====
  static const Color claudeTerracotta = Color(0xFFD97757);
  static const Color claudeIndigo = Color(0xFF5B5BD6);

  // Semantic accents (legacy নাম — পুরো অ্যাপ জুড়ে ব্যবহৃত)
  static const Color accentBlue = claudeIndigo;
  static const Color accentPurple = Color(0xFF8B5CF6);
  static const Color accentGreen = Color(0xFF22C55E);

  static const Color danger = Color(0xFFEF4444);
  static const Color success = Color(0xFF22C55E);

  // Text — dark theme
  static const Color textPrimaryDark = Color(0xFFF5F4EF); // crisp off-white
  static const Color textSecondaryDark = Color(0xFF9B9A95); // muted warm gray

  // Text — light theme
  static const Color textPrimaryLight = Color(0xFF141413); // deep charcoal ink
  static const Color textSecondaryLight = Color(0xFF6B6A65); // muted warm gray
}
