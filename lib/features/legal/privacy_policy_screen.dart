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
            'PaperPilot is stored in the app\'s private storage on '
            'your phone. PaperPilot has no server of its own and '
            'never uploads your document files anywhere. The only '
            'exception is the optional AI features described '
            'below, which send text excerpts — never files.',
      ),
      (
        'Scanning and text recognition',
        'Document scanning and text recognition (OCR) run on your '
            'device using Google ML Kit. Page images are processed '
            'locally; PaperPilot does not send them to any cloud '
            'service.',
      ),
      (
        'AI features (optional)',
        'AI Notes, AI Quiz, AI Viva Questions and AI subject '
            'detection use Google Gemini through Firebase AI Logic. '
            'When you use them, a text excerpt of the chosen '
            'document (for subject detection, a short excerpt) is '
            'sent to Google to generate the result. Nothing is '
            'sent unless you use an AI feature or import a '
            'document whose subject PaperPilot cannot identify on '
            'the device. Smart Notes and all document tools work '
            'fully offline and send nothing.',
      ),
      (
        'Sign-in',
        'Sign-in is optional. Google Sign-In is '
            'handled by Firebase Authentication and gives PaperPilot '
            'only your name, email and profile photo, stored on this '
            'device for display. The university CMS option is a local '
            'profile stored only on this device — it is not connected '
            'to any university system.',
      ),
      (
        'No tracking, no ads',
        'PaperPilot contains no advertising and no analytics '
            'trackers. The only third-party services are Google '
            'Sign-In (Firebase Authentication) and the optional AI '
            'features (Firebase AI Logic / Google Gemini) described '
            'above.',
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
