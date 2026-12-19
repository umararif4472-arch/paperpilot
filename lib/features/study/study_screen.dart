import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/human_error.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../data/models/study_plan_model.dart';
import '../../providers/app_provider.dart';
import '../../services/ai_study_service.dart';
import '../../services/ai_cam_service.dart';
import '../../services/file_readers.dart';
import '../../services/pdf_ops_service.dart';
import '../../services/pdf_text.dart';
import '../../services/smart_notes.dart';
import '../../services/study_planner.dart';
import '../viewer/file_viewer_screens.dart';
import 'ai_result_screens.dart';
import 'upgrade_screen.dart';

/// AI Study OS home: revision planner per subject + AI study
/// tools (Premium) + offline Smart Notes (free, not AI).
class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key});

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  String? _subjectId;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    _subjectId ??= app.subjects.firstOrNull?.id;
    if (_subjectId != null && app.subjectById(_subjectId) == null) {
      _subjectId = app.subjects.firstOrNull?.id;
    }
    final subject = app.subjectById(_subjectId);
    final docs = subject == null
        ? const <DocumentModel>[]
        : app.documentsForSubject(subject.id);
    final plan = subject == null ? null : app.planForSubject(subject.id);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Study',
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.obsidian,
                          letterSpacing: -0.5,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Your subjects, planned for the exam.',
                        style: TextStyle(color: AppTheme.mutedText),
                      ),
                    ],
                  ),
                ),
                _PremiumPill(isPremium: app.isPremium),
              ],
            ),
            const SizedBox(height: 18),
            if (app.subjects.isEmpty)
              const _EmptyCard(
                icon: Icons.school_outlined,
                title: 'Create your first subject',
                body:
                    'Subjects are yours — PaperPilot never presets '
                    'them. Create one in Settings → My Subjects, then '
                    'import slides, assignments and quizzes: they are '
                    'filed under the subject automatically.',
              )
            else ...[
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final s in app.subjects)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            '${s.name} (${app.documentsForSubject(s.id).length})',
                          ),
                          selected: _subjectId == s.id,
                          onSelected: (_) => setState(() => _subjectId = s.id),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _TypeSummary(app: app, subjectId: subject!.id),
              const SizedBox(height: 22),
              _PlannerSection(
                subjectId: subject.id,
                subjectName: subject.name,
                documents: docs,
                plan: plan,
              ),
              const SizedBox(height: 26),
              const _SectionTitle('AI study tools'),
              const SizedBox(height: 4),
              Text(
                app.isPremium
                    ? 'Premium AI today: ${app.aiUsageToday}/'
                          '${AppProvider.aiDailyCap} generations used. '
                          'Needs internet.'
                    : 'Premium AI (Rs 299/month). Smart Notes below '
                          'is free and offline.',
                style: const TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 10),
              _AiTools(documents: docs, subjectId: subject.id),
            ],
          ],
        ),
      ),
    );
  }
}

class _PremiumPill extends StatelessWidget {
  final bool isPremium;
  const _PremiumPill({required this.isPremium});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const UpgradeScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppTheme.obsidian,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.workspace_premium_outlined,
              color: AppTheme.gold,
              size: 16,
            ),
            const SizedBox(width: 6),
            Text(
              isPremium ? 'Premium' : 'Go Premium',
              style: const TextStyle(
                color: AppTheme.champagne,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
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
    return Text(
      text,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: AppTheme.obsidian,
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppTheme.goldDark, size: 28),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppTheme.obsidian,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(color: AppTheme.mutedText, height: 1.45),
          ),
        ],
      ),
    );
  }
}

/// Counts per document type inside the subject.
class _TypeSummary extends StatelessWidget {
  final AppProvider app;
  final String subjectId;
  const _TypeSummary({required this.app, required this.subjectId});

  @override
  Widget build(BuildContext context) {
    final counts = {
      for (final type in DocType.values)
        type: app.documentsForType(type, subjectId: subjectId).length,
    };
    final present = counts.entries.where((e) => e.value > 0).toList();
    if (present.isEmpty) {
      return const Text(
        'No files in this subject yet. Import lecture slides, an '
        'assignment or a quiz and PaperPilot files it here.',
        style: TextStyle(color: AppTheme.mutedText, height: 1.45),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in present)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.chipBackground,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '${e.key.sectionLabel} · ${e.value}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.obsidian,
              ),
            ),
          ),
      ],
    );
  }
}

class _PlannerSection extends StatelessWidget {
  final String subjectId;
  final String subjectName;
  final List<DocumentModel> documents;
  final StudyPlanModel? plan;
  const _PlannerSection({
    required this.subjectId,
    required this.subjectName,
    required this.documents,
    required this.plan,
  });

  Future<void> _pickExamDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: plan?.examDate ?? now.add(const Duration(days: 14)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Exam date for $subjectName',
    );
    if (picked == null || !context.mounted) return;
    await context.read<AppProvider>().createOrUpdatePlan(
      subjectId: subjectId,
      examDate: picked,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final currentPlan = app.planForSubject(subjectId);
    final schedule = currentPlan == null
        ? const <DateTime, List<StudyTask>>{}
        : StudyPlanner.buildSchedule(plan: currentPlan, documents: documents);
    final allTasks = schedule.values.expand((t) => t).toList();
    final doneCount = allTasks.where((t) => t.done).length;
    final today = DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Revision plan')),
            TextButton.icon(
              onPressed: () => _pickExamDate(context),
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(currentPlan == null ? 'Set exam date' : 'Change'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (currentPlan == null)
          const Text(
            'Set your exam date and PaperPilot spreads this '
            'subject\'s slides, assignments and quizzes across the '
            'days before it — quizzes and past papers get extra '
            'weight, and the last days become a full revision pass.',
            style: TextStyle(color: AppTheme.mutedText, height: 1.45),
          )
        else if (documents.isEmpty)
          const Text(
            'Exam date saved. Add files to this subject and the '
            'plan builds itself.',
            style: TextStyle(color: AppTheme.mutedText, height: 1.45),
          )
        else if (schedule.isEmpty)
          const Text(
            'The exam date has passed. Set a new date to plan again.',
            style: TextStyle(color: AppTheme.mutedText, height: 1.45),
          )
        else ...[
          Text(
            'Exam ${_fmt(currentPlan.examDate)} · '
            '$doneCount of ${allTasks.length} tasks done',
            style: const TextStyle(
              color: AppTheme.mutedText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: allTasks.isEmpty ? 0 : doneCount / allTasks.length,
              minHeight: 8,
              backgroundColor: AppTheme.chipBackground,
              color: AppTheme.gold,
            ),
          ),
          const SizedBox(height: 14),
          for (final entry in schedule.entries) ...[
            Text(
              entry.key == todayKey
                  ? 'Today · ${_fmt(entry.key)}'
                  : _fmt(entry.key),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: entry.key == todayKey
                    ? AppTheme.goldDark
                    : AppTheme.obsidian,
              ),
            ),
            const SizedBox(height: 6),
            for (final task in entry.value)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: task.done,
                onChanged: (_) => app.toggleStudyTask(currentPlan, task.id),
                title: Text(
                  '${task.actionLabel}: ${task.document.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    decoration: task.done ? TextDecoration.lineThrough : null,
                    color: task.done ? AppTheme.mutedText : AppTheme.obsidian,
                  ),
                ),
                subtitle: Text(task.document.docType.label),
                secondary: IconButton(
                  tooltip: 'Open',
                  icon: const Icon(Icons.open_in_new_outlined, size: 18),
                  onPressed: () => openDocumentViewer(context, task.document),
                ),
              ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }

  static String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';
}

class _AiTools extends StatelessWidget {
  final List<DocumentModel> documents;
  final String subjectId;
  const _AiTools({required this.documents, required this.subjectId});

  Future<DocumentModel?> _pickDocument(
    BuildContext context,
    String title,
    String subtitle,
  ) {
    return showModalBottomSheet<DocumentModel>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(subtitle),
            ),
            for (final d in documents)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(
                  d.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(d.docType.label),
                onTap: () => Navigator.pop(sheetContext, d),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _runAi(BuildContext context, String feature) async {
    final app = context.read<AppProvider>();
    if (!app.isPremium) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const UpgradeScreen()),
      );
      return;
    }
    if (app.aiCapReached) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Daily AI limit reached (20 generations). It resets '
            'tomorrow — Smart Notes still works offline.',
          ),
        ),
      );
      return;
    }
    if (documents.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a document to this subject first.')),
      );
      return;
    }
    final doc = await _pickDocument(
      context,
      '$feature from…',
      'Premium AI, made from your document. Needs internet.',
    );
    if (doc == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text('$feature is working on ${doc.name}…'),
        duration: const Duration(seconds: 50),
      ),
    );
    try {
      final text = await _documentText(doc);
      if (text.trim().length < 200) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'No readable text found in that file (it may be '
              'a scanned image). Use Extract text on it first, '
              'then try AI again.',
            ),
          ),
        );
        return;
      }
      final Widget screen;
      switch (feature) {
        case 'AI Notes':
          final notes = await AiStudyService.generateNotes(doc.name, text);
          screen = AiNotesScreen(
            documentName: doc.name,
            notes: notes,
            subjectId: subjectId,
          );
        case 'AI Quiz':
          final questions = await AiStudyService.generateQuiz(doc.name, text);
          screen = AiQuizScreen(documentName: doc.name, questions: questions);
        default:
          final questions = await AiStudyService.generateViva(doc.name, text);
          screen = AiVivaScreen(documentName: doc.name, questions: questions);
      }
      await app.recordAiUse();
      messenger.hideCurrentSnackBar();
      if (!context.mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(humanError(e))));
    }
  }

  Future<void> _smartNotes(BuildContext context) async {
    if (documents.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a document to this subject first.')),
      );
      return;
    }
    final doc = await _pickDocument(
      context,
      'Smart Notes from…',
      'Free and offline. Key sentences picked on your phone — not AI.',
    );
    if (doc == null || !context.mounted) return;
    try {
      final text = await _documentText(doc);
      final notes = SmartNotes.build(doc.name, text);
      if (!context.mounted) return;
      if (notes == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Not enough readable text in that file for Smart '
              'Notes. Try Extract text on it first.',
            ),
          ),
        );
        return;
      }
      await context.read<AppProvider>().saveNote(
        title: 'Smart Notes — ${doc.name}',
        body: notes,
        subjectId: subjectId,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Smart Notes saved to your Notes.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(humanError(e))));
    }
  }

  /// Full readable text for AI / Smart Notes (v1.13.2).
  /// PDFs: embedded text first (exact, instant), then the OCR
  /// snippet stored at import, then on-device OCR of the first
  /// pages — previously PDFs/images only ever got the import
  /// snippet, so most lecture PDFs failed as "not enough text".
  Future<String> _documentText(DocumentModel doc) async {
    final stored = (doc.ocrText ?? '').trim();
    final bytes = await File(doc.path).readAsBytes();
    final direct = switch (doc.extension) {
      'docx' => docxToText(bytes),
      'pptx' => pptxSlides(bytes).map((s) => s.text).join('\n'),
      'xlsx' => xlsxSheets(
        bytes,
      ).map((s) => s.rows.expand((r) => r).join(' ')).join('\n'),
      'txt' || 'md' || 'csv' || 'json' => decodeTextFile(bytes),
      'pdf' => () {
        final embedded = extractPdfText(bytes);
        return pdfTextLooksReadable(embedded) ? embedded : '';
      }(),
      _ => '',
    };
    if (direct.trim().length >= 200) return direct;
    if (stored.length >= 200) return stored;
    // Scanned PDF / image: OCR now instead of giving up.
    final ocr = await _ocrDocumentText(doc);
    final best = [
      direct,
      stored,
      ocr,
    ].reduce((a, b) => a.trim().length >= b.trim().length ? a : b);
    return best;
  }

  Future<String> _ocrDocumentText(DocumentModel doc) async {
    if (!AiCamService.isSupported) return '';
    try {
      if (doc.isImage) {
        final outcome = await AiCamService.extractTextDetailed(doc.path)
            .timeout(const Duration(seconds: 30));
        return outcome.text;
      }
      if (!doc.isPdf) return '';
      final pages = await PdfOpsService.renderPages(
        inputPath: doc.path,
        outputDir:
            '${File(doc.path).parent.path}/ai_ocr_'
            '${DateTime.now().millisecondsSinceEpoch}',
      ).timeout(const Duration(seconds: 60));
      final buffer = StringBuffer();
      for (final page in pages.take(6)) {
        final outcome = await AiCamService.extractTextDetailed(page)
            .timeout(const Duration(seconds: 30));
        buffer.writeln(outcome.text);
        if (buffer.length > 12000) break;
      }
      return buffer.toString();
    } catch (e) {
      debugPrint('AI document OCR fallback failed: $e');
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return Column(
      children: [
        _ToolTile(
          icon: Icons.auto_awesome_outlined,
          title: 'AI Notes',
          subtitle: 'Simple-English summary from any document',
          premium: true,
          unlocked: app.isPremium,
          onTap: () => _runAi(context, 'AI Notes'),
        ),
        _ToolTile(
          icon: Icons.quiz_outlined,
          title: 'AI Quiz',
          subtitle: 'MCQs with answers and explanations',
          premium: true,
          unlocked: app.isPremium,
          onTap: () => _runAi(context, 'AI Quiz'),
        ),
        _ToolTile(
          icon: Icons.record_voice_over_outlined,
          title: 'AI Viva Questions',
          subtitle: 'Likely viva questions with model answers',
          premium: true,
          unlocked: app.isPremium,
          onTap: () => _runAi(context, 'AI Viva Questions'),
        ),
        _ToolTile(
          icon: Icons.bolt_outlined,
          title: 'Smart Notes (offline)',
          subtitle: 'Free · key points picked on your phone · not AI',
          premium: false,
          unlocked: true,
          onTap: () => _smartNotes(context),
        ),
      ],
    );
  }
}

class _ToolTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool premium;
  final bool unlocked;
  final VoidCallback onTap;
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.premium,
    required this.unlocked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.obsidian,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppTheme.gold, size: 21),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(subtitle),
          trailing: premium
              ? Icon(
                  unlocked
                      ? Icons.workspace_premium_outlined
                      : Icons.lock_outline,
                  color: AppTheme.goldDark,
                  size: 20,
                )
              : const Icon(Icons.chevron_right, color: AppTheme.mutedText),
          onTap: onTap,
        ),
      ),
    );
  }
}
