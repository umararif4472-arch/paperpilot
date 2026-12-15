import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/subject_widgets.dart';
import '../../providers/app_provider.dart';
import '../../services/google_auth_service.dart';
import '../auth/sign_in_screen.dart';
import '../legal/privacy_policy_screen.dart';
import '../study/upgrade_screen.dart';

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
            _ProfileCard(),
            const SizedBox(height: 16),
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
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit subject',
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: AppTheme.goldDark,
                      ),
                      onPressed: () => showEditSubjectDialog(context, s),
                    ),
                    IconButton(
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
                  ],
                ),
              ),
            _SettingTile(
              icon: Icons.workspace_premium_outlined,
              title: 'PaperPilot Premium',
              subtitle: app.isPremium
                  ? 'Premium is active on this device (testing).'
                  : 'AI Notes, AI Quiz and AI Viva. The toolkit '
                        'stays free.',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const UpgradeScreen()),
              ),
            ),
            const _SettingTile(
              icon: Icons.storage_outlined,
              title: 'Storage',
              subtitle: 'Your files are stored locally on this device.',
            ),
            _SettingTile(
              icon: Icons.lock_outline,
              title: 'Privacy Policy',
              subtitle: 'Offline-first. AI features send text excerpts only.',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
              ),
            ),
            const _SettingTile(
              icon: Icons.auto_awesome_outlined,
              title: 'AI in PaperPilot',
              subtitle:
                  'Scanning and text recognition run on your phone. '
                  'AI study tools and subject detection send a text '
                  'excerpt to Google Gemini — never your files.',
            ),
            const _SettingTile(
              icon: Icons.info_outline,
              title: 'About PaperPilot',
              subtitle:
                  'Version 1.13.1 — Your documents. Organized. '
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

class _ProfileCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final profile = app.profile;
    if (profile == null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.obsidian,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(Icons.person_outline, color: AppTheme.champagne),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Not signed in',
                    style: TextStyle(
                      color: AppTheme.ivory,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Google or university CMS — optional.',
                    style: TextStyle(color: AppTheme.champagne, fontSize: 12),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SignInScreen()),
              ),
              child: const Text('Sign in'),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        border: Border.all(color: AppTheme.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: AppTheme.obsidian,
                backgroundImage: profile.photoUrl != null
                    ? NetworkImage(profile.photoUrl!)
                    : null,
                child: profile.photoUrl == null
                    ? Text(
                        profile.initials,
                        style: const TextStyle(color: AppTheme.champagne),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      profile.isGoogle
                          ? (profile.email ?? '')
                          : 'University CMS profile (this device)',
                      style: const TextStyle(
                        color: AppTheme.mutedText,
                        fontSize: 12,
                      ),
                    ),
                    if (profile.rollNumber != null)
                      Text(
                        profile.rollNumber!,
                        style: const TextStyle(
                          color: AppTheme.goldDark,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.badge_outlined, size: 16),
                label: Text(
                  profile.rollNumber == null
                      ? 'Add roll number'
                      : 'Edit roll number',
                ),
                onPressed: () async {
                  final controller = TextEditingController(
                    text: profile.rollNumber ?? '',
                  );
                  final roll = await showDialog<String>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: const Text('Roll number'),
                      content: TextField(
                        controller: controller,
                        decoration: const InputDecoration(
                          hintText: 'F24-BSSE-0072',
                        ),
                        textCapitalization: TextCapitalization.characters,
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(d),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(d, controller.text),
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  );
                  if (roll != null && context.mounted) {
                    final err = await context
                        .read<AppProvider>()
                        .updateRollNumber(roll);
                    if (err != null && context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(err)));
                    }
                  }
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.logout, size: 16),
                label: const Text('Sign out'),
                onPressed: () async {
                  await GoogleAuthService.signOut();
                  if (context.mounted) {
                    await context.read<AppProvider>().signOut();
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
