import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// PaperPilot logo: obsidian rounded square with a champagne-gold
/// document and gold paper-plane. Asset generated from the brand mark.
class PaperPilotLogo extends StatelessWidget {
  final double size;
  const PaperPilotLogo({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset(
        'assets/logo/paperpilot_logo.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

/// Wordmark: "PaperPilot" in editorial type with the gold tagline rule.
class PaperPilotWordmark extends StatelessWidget {
  final double fontSize;
  const PaperPilotWordmark({super.key, this.fontSize = 21});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              color: AppTheme.obsidian,
              letterSpacing: -0.5,
            ),
            children: const [
              TextSpan(text: 'Paper'),
              TextSpan(
                text: 'Pilot',
                style: TextStyle(color: AppTheme.goldDark),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Container(width: 34, height: 2.5, color: AppTheme.gold),
      ],
    );
  }
}
