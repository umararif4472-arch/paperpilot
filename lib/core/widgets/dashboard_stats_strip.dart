import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Human-readable byte size (B / KB / MB / GB), one decimal.
String formatBytes(num bytes) {
  if (bytes < 1024) return '${bytes.round()} B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

/// At-a-glance dashboard strip for Home — the summary idea from
/// the "Dashboard V22" reel Umar approved, rebuilt in the
/// PaperPilot brand: frosted obsidian glass cards, gold numbers,
/// warm ivory labels. All values are REAL (provider counts and
/// on-disk sizes) and count up with a short ease-out tween when
/// Home opens.
class DashboardStatsStrip extends StatelessWidget {
  final int documents;
  final int subjects;
  final int storageBytes;

  const DashboardStatsStrip({
    super.key,
    required this.documents,
    required this.subjects,
    required this.storageBytes,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.description_outlined,
            label: 'Documents',
            child: TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: documents),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOut,
              builder: (context, value, _) => _NumberText('$value'),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.folder_outlined,
            label: 'Subjects',
            child: TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: subjects),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOut,
              builder: (context, value, _) => _NumberText('$value'),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.storage_outlined,
            label: 'Storage',
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: storageBytes.toDouble()),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOut,
              builder: (context, value, _) => _NumberText(formatBytes(value)),
            ),
          ),
        ),
      ],
    );
  }
}

class _NumberText extends StatelessWidget {
  final String text;
  const _NumberText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: AppTheme.gold,
        fontSize: 21,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget child;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
          decoration: BoxDecoration(
            // Frosted dark glass on obsidian.
            color: AppTheme.darkSurface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppTheme.champagne.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: AppTheme.champagne),
              const SizedBox(height: 8),
              child,
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFCFC9BC),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
