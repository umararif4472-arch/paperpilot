import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// In-app privacy policy — honest and short, matching what the
/// app actually does: everything is stored on the device.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const sections = <(String, String)>[
      (
        'Your files stay on your device',
        'Every document, scan, note and subject you create in '
            'PaperPilot is stored only in the app\'s private storage '
            'on your phone. PaperPilot has no server and never '
            'uploads your documents anywhere.',
      ),
      (
        'Scanning and text recognition',
        'Document scanning and text recognition (OCR) run on your '
            'device using Google ML Kit. Page images are processed '
            'locally; PaperPilot does not send them to any cloud '
            'service.',
      ),
      (
        'Sign-in',
        'Sign-in is optional. Google Sign-In (when configured) is '
            'handled by Firebase Authentication and gives PaperPilot '
            'only your name, email and profile photo, stored on this '
            'device for display. The university CMS option is a local '
            'profile stored only on this device — it is not connected '
            'to any university system.',
      ),
      (
        'No tracking, no ads',
        'PaperPilot contains no advertising, no analytics trackers '
            'and no third-party data sharing.',
      ),
      (
        'Deleting your data',
        'Deleting a document or note inside the app removes it from '
            'this device. Uninstalling PaperPilot removes all of its '
            'local data. Signing out removes your local profile.',
      ),
      (
        'Contact',
        'PaperPilot is developed by Umar Arif Rana. Questions about '
            'this policy can be sent through the app\'s store listing.',
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Privacy Policy',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppTheme.obsidian,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'PaperPilot — Your documents. Organized. Optimized. Ready.\n'
            'Last updated: December 2026',
            style: TextStyle(color: AppTheme.mutedText, height: 1.5),
          ),
          const SizedBox(height: 20),
          for (final (title, body) in sections) ...[
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.obsidian,
              ),
            ),
            const SizedBox(height: 6),
            Text(body, style: const TextStyle(height: 1.6, fontSize: 14)),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}
