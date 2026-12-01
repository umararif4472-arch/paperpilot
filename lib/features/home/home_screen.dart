import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/create_flows.dart';
import '../../core/widgets/logo.dart';
import '../../core/widgets/subject_widgets.dart';
import '../../providers/app_provider.dart';
import '../text_tool/text_tool_screen.dart';

/// Editorial Paper home: generous whitespace, strong type hierarchy,
/// obsidian + gold, subtle borders instead of shadows.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _soon(BuildContext context, String tool) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$tool is in development — coming soon.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final usedMb = app.totalSize / (1024 * 1024);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Brand row
            Row(
              children: [
                const PaperPilotLogo(size: 46),
                const SizedBox(width: 12),
                const PaperPilotWordmark(),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppTheme.border),
                    borderRadius: BorderRadius.circular(20),
                    color: AppTheme.pureWhite,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.offline_bolt_outlined,
                        size: 14,
                        color: AppTheme.goldDark,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Offline AI',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.obsidian,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 34),

            Text(
              _greeting,
              style: const TextStyle(
                fontSize: 14,
                color: AppTheme.mutedText,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Your documents,\nunder control.',
              style: TextStyle(
                fontSize: 34,
                height: 1.12,
                fontWeight: FontWeight.w800,
                color: AppTheme.obsidian,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Your documents. Organized. Optimized. Ready.',
              style: TextStyle(fontSize: 13.5, color: AppTheme.mutedText),
            ),
            const SizedBox(height: 28),

            // Primary action — Scan (obsidian card, gold action)
            GestureDetector(
              onTap: () => scanWithAiCam(context),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppTheme.obsidian,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.gold,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.document_scanner_rounded,
                            color: AppTheme.obsidian,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Scan Document',
                              style: TextStyle(
                                color: AppTheme.ivory,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'AI CAM • auto-detects the subject',
                              style: TextStyle(
                                color: AppTheme.champagne,
                                fontSize: 11,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Edge detection, auto-crop and clean filters — then '
                      'PaperPilot files it under the right subject for you.',
                      style: TextStyle(
                        color: Color(0xFFB9B7B0),
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.gold,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Start scanning',
                            style: TextStyle(
                              color: AppTheme.obsidian,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: AppTheme.obsidian,
                            size: 17,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 28),

            const _SectionTitle('Quick Actions'),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.document_scanner_outlined,
                    title: 'Scan',
                    subtitle: 'AI Cam',
                    onTap: () => scanWithAiCam(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.image_outlined,
                    title: 'Images to PDF',
                    subtitle: 'Working',
                    onTap: () => createPdfFromGallery(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.compress_outlined,
                    title: 'Compress PDF',
                    subtitle: 'In development',
                    muted: true,
                    onTap: () => _soon(context, 'Compress PDF'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.merge_type_outlined,
                    title: 'Merge PDFs',
                    subtitle: 'In development',
                    muted: true,
                    onTap: () => _soon(context, 'Merge PDFs'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.text_snippet_outlined,
                    title: 'Text to PDF',
                    subtitle: 'Working',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const TextToolScreen(mode: TextToolMode.pdf),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.description_outlined,
                    title: 'Text to Word',
                    subtitle: 'Working',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const TextToolScreen(mode: TextToolMode.word),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),

            // Subjects
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const _SectionTitle('My Subjects'),
                TextButton.icon(
                  onPressed: () => showCreateSubjectDialog(context),
                  icon: const Icon(
                    Icons.add,
                    size: 18,
                    color: AppTheme.goldDark,
                  ),
                  label: const Text(
                    'New',
                    style: TextStyle(color: AppTheme.goldDark),
                  ),
                ),
              ],
            ),
            if (app.subjects.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.pureWhite,
                  border: Border.all(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Text(
                  'Create your subjects — Physics, History, anything — and '
                  'PaperPilot learns to file your notes under them '
                  'automatically.',
                  style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
                ),
              )
            else
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: app.subjects.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final s = app.subjects[index];
                    final count =
                        app.documentsForSubject(s.id).length +
                        app.notesForSubject(s.id).length;
                    return Container(
                      width: 132,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Color(s.colorValue),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Icon(
                            Icons.book_rounded,
                            color: AppTheme.champagne,
                            size: 20,
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.ivory,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '$count items',
                                style: const TextStyle(
                                  color: Color(0xFFB9B7B0),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 30),

            // Recent documents
            const _SectionTitle('Recent Documents'),
            const SizedBox(height: 12),
            if (app.documents.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 34),
                decoration: BoxDecoration(
                  color: AppTheme.pureWhite,
                  border: Border.all(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Column(
                  children: [
                    PaperPilotLogo(size: 54),
                    SizedBox(height: 14),
                    Text(
                      'Nothing here yet',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    SizedBox(height: 5),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 30),
                      child: Text(
                        'Scan your first document and it will appear here, '
                        'beautifully filed.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.mutedText,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              ...app.documents.take(3).map((document) {
                final subject = app.subjectById(document.subjectId);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppTheme.pureWhite,
                      border: Border.all(color: AppTheme.border),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ListTile(
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppTheme.obsidian,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          document.isWord
                              ? Icons.description_outlined
                              : Icons.picture_as_pdf_outlined,
                          color: AppTheme.champagne,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        document.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${document.isWord ? 'Word' : 'PDF'} • '
                        '${document.formattedSize} • ${document.formattedDate}'
                        '${subject == null ? '' : ' • ${subject.name}'}',
                      ),
                      trailing: document.favorite
                          ? const Icon(
                              Icons.star_rounded,
                              color: AppTheme.gold,
                              size: 20,
                            )
                          : null,
                    ),
                  ),
                );
              }),
            const SizedBox(height: 18),

            // Storage overview
            Container(
              width: double.infinity,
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Local storage',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        '${usedMb.toStringAsFixed(1)} MB • '
                        '${app.documents.length} documents • '
                        '${app.notes.length} notes',
                        style: const TextStyle(
                          color: AppTheme.mutedText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (usedMb / 100).clamp(0.02, 1),
                      minHeight: 6,
                      backgroundColor: AppTheme.chipBackground,
                      color: AppTheme.gold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Everything lives on this device. No account, no cloud.',
                    style: TextStyle(color: AppTheme.mutedText, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 22, height: 2.5, color: AppTheme.gold),
        const SizedBox(width: 10),
        Text(
          text,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppTheme.obsidian,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool muted;
  final VoidCallback onTap;
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = muted ? AppTheme.mutedText : AppTheme.obsidian;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.pureWhite,
          border: Border.all(color: AppTheme.border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              color: muted ? AppTheme.mutedText : AppTheme.goldDark,
              size: 24,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(fontWeight: FontWeight.w700, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: AppTheme.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}
