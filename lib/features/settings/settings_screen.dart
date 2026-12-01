import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/subject_widgets.dart';
import '../../providers/app_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Settings',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: AppTheme.dark,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Manage your PaperPilot experience.',
              style: TextStyle(color: AppTheme.secondaryText),
            ),
            const SizedBox(height: 28),
            _SettingTile(
              icon: Icons.school_outlined,
              title: 'My Subjects',
              subtitle: app.subjects.isEmpty
                  ? 'No subjects yet — create your first one.'
                  : '${app.subjects.length} subject(s): '
                        '${app.subjects.map((s) => s.name).join(', ')}',
              onTap: () => showCreateSubjectDialog(context),
            ),
            for (final s in app.subjects)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 16),
                leading: CircleAvatar(
                  backgroundColor: Color(s.colorValue),
                  radius: 14,
                  child: const Icon(
                    Icons.book_outlined,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
                title: Text(s.name),
                subtitle: Text(
                  s.keywords.isEmpty
                      ? 'No seed keywords'
                      : s.keywords.join(', '),
                ),
                trailing: IconButton(
                  tooltip: 'Delete subject',
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.redAccent,
                  ),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: Text('Delete ${s.name}?'),
                        content: const Text(
                          'Its files and notes will move to Unsorted. '
                          'They will not be deleted.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(d, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(d, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true && context.mounted) {
                      await context.read<AppProvider>().deleteSubject(s);
                    }
                  },
                ),
              ),
            const _SettingTile(
              icon: Icons.storage_outlined,
              title: 'Storage',
              subtitle: 'Your files are stored locally on this device.',
            ),
            const _SettingTile(
              icon: Icons.lock_outline,
              title: 'Privacy',
              subtitle: 'Offline-first. Nothing leaves your phone.',
            ),
            const _SettingTile(
              icon: Icons.auto_awesome_outlined,
              title: 'AI on this device',
              subtitle:
                  'Scanning, text recognition and subject detection all '
                  'run on your phone. Nothing is uploaded.',
            ),
            const _SettingTile(
              icon: Icons.info_outline,
              title: 'About PaperPilot',
              subtitle:
                  'Version 1.3.0 — Your documents. Organized. '
                  'Optimized. Ready.',
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _SettingTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      leading: CircleAvatar(
        backgroundColor: AppTheme.chipBackground,
        child: Icon(icon, color: AppTheme.primary),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: onTap == null
          ? null
          : const Icon(Icons.add_circle_outline, color: AppTheme.primary),
      onTap: onTap,
    );
  }
}
