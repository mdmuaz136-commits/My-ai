import 'package:flutter/material.dart';

/// Seek Hunter-এর রঙের সংজ্ঞা।
/// এগুলোই মাস্টার প্রম্পটের UI স্পেসিফিকেশন অনুযায়ী চূড়ান্ত রঙ।
class AppColors {
  AppColors._();

  // Dark theme
  static const Color darkBackground = Color(0xFF0B0F19);
  static const Color darkSurface = Color(0xFF131826);
  static const Color darkSurfaceHigh = Color(0xFF1C2234);

  // Light theme
  static const Color lightBackground = Color(0xFFF7F8FC);
  static const Color lightSurface = Color(0xFFFFFFFF);

  // Accent (নীল/বেগুনি)
  static const Color accentBlue = Color(0xFF6366F1);
  static const Color accentPurple = Color(0xFF8B5CF6);
  static const Color accentGreen = Color(0xFF22C55E);

  static const Color danger = Color(0xFFEF4444);
  static const Color success = Color(0xFF22C55E);

  // Text
  static const Color textPrimaryDark = Color(0xFFE7EAF3);
  static const Color textSecondaryDark = Color(0xFF9AA3B8);
  static const Color textPrimaryLight = Color(0xFF111527);
  static const Color textSecondaryLight = Color(0xFF5A6172);
}
