import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Seek Hunter-এর ছোট লোগো (গ্রেডিয়েন্ট বাক্স + আইকন)।
class SeekHunterLogo extends StatelessWidget {
  const SeekHunterLogo({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.accentBlue, AppColors.accentPurple],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(Icons.travel_explore, size: size * 0.55),
    );
  }
}
