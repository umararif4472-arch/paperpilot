import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/app_provider.dart';

/// Premium upgrade screen. Honest state: real billing arrives
/// with the Play Store launch (Google Play Billing); nothing is
/// charged now. A clearly-labelled testing switch unlocks the
/// Premium UI locally so it can be tried before launch.
class UpgradeScreen extends StatelessWidget {
  const UpgradeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('PaperPilot Premium')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppTheme.obsidian,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.workspace_premium_outlined,
                      color: AppTheme.gold,
                      size: 34,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Study smarter, not longer.',
                      style: TextStyle(
                        color: AppTheme.ivory,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      app.isPremium
                          ? 'Premium is active on this device.'
                          : 'Everything in the toolkit stays free. '
                                'Premium adds the AI study tools.',
                      style: const TextStyle(color: AppTheme.champagne),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const _Benefit(
                icon: Icons.auto_awesome_outlined,
                title: 'AI Notes',
                body:
                    'Simple-English summary notes made from any '
                    'lecture, slide deck or document.',
              ),
              const _Benefit(
                icon: Icons.quiz_outlined,
                title: 'AI Quiz',
                body:
                    'MCQs with answers and explanations, generated '
                    'from your own material.',
              ),
              const _Benefit(
                icon: Icons.record_voice_over_outlined,
                title: 'AI Viva Questions',
                body:
                    'Likely viva questions with model answers, so '
                    'you walk in prepared.',
              ),
              const _Benefit(
                icon: Icons.all_inclusive_outlined,
                title: 'Generous daily AI',
                body:
                    'Up to 20 AI generations every day while Premium '
                    'is active.',
              ),
              const SizedBox(height: 8),
              const Text(
                'Choose your plan',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.obsidian,
                ),
              ),
              const SizedBox(height: 12),
              const _PlanCard(
                title: '1 Month',
                price: 'Rs 299',
                perMonth: 'Rs 299 / month',
                highlighted: false,
              ),
              const SizedBox(height: 12),
              const _PlanCard(
                title: '3 Months',
                price: 'Rs 799',
                perMonth: 'Rs 266 / month',
                highlighted: true,
                badge: 'BEST DEAL · SAVE Rs 98',
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.ivory,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Text(
                  'Premium billing is not live yet — it arrives with '
                  'the Play Store launch. Nothing is charged now, '
                  'and every current PaperPilot feature stays free.',
                  style: TextStyle(color: AppTheme.obsidian, height: 1.45),
                ),
              ),
              const SizedBox(height: 18),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Unlock Premium (testing only)'),
                subtitle: const Text(
                  'For trying the Premium screens before launch. '
                  'This switch will not be in the store release.',
                ),
                value: app.isPremium,
                onChanged: (v) =>
                    context.read<AppProvider>().setPremiumForTesting(v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _Benefit({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.obsidian,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppTheme.gold, size: 21),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppTheme.obsidian,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: const TextStyle(
                    color: AppTheme.mutedText,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One Premium plan. The 3-month plan is Umar's highlighted
/// deal (Rs 799, ~Rs 266/month, save Rs 98 vs monthly).
class _PlanCard extends StatelessWidget {
  final String title;
  final String price;
  final String perMonth;
  final bool highlighted;
  final String? badge;
  const _PlanCard({
    required this.title,
    required this.price,
    required this.perMonth,
    required this.highlighted,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: highlighted ? AppTheme.obsidian : AppTheme.pureWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted ? AppTheme.gold : AppTheme.border,
          width: highlighted ? 1.6 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.gold,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badge!,
                style: const TextStyle(
                  color: AppTheme.obsidian,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: highlighted ? AppTheme.ivory : AppTheme.obsidian,
                  ),
                ),
              ),
              Text(
                price,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: highlighted ? AppTheme.gold : AppTheme.obsidian,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            perMonth,
            style: TextStyle(
              color: highlighted ? AppTheme.champagne : AppTheme.mutedText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
