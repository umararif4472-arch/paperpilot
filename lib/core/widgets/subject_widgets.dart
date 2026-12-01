import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/subject_model.dart';
import '../../providers/app_provider.dart';
import '../theme/app_theme.dart';

/// Dialog to create a user subject. Returns the created subject, or null.
Future<SubjectModel?> showCreateSubjectDialog(BuildContext context) {
  final nameController = TextEditingController();
  final keywordsController = TextEditingController();
  return showDialog<SubjectModel>(
    context: context,
    builder: (dialogContext) {
      String? error;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('New subject'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Subject name',
                  hintText: 'e.g. Physics, History, Biology',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: keywordsController,
                decoration: const InputDecoration(
                  labelText: 'Keywords (optional)',
                  hintText: 'motion, force, velocity',
                  helperText: 'Helps PaperPilot recognise this subject later.',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final subject = await dialogContext
                      .read<AppProvider>()
                      .createSubject(
                        name: nameController.text,
                        keywords: keywordsController.text.split(','),
                      );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, subject);
                  }
                } catch (e) {
                  setState(
                    () => error = e.toString().replaceFirst('Exception: ', ''),
                  );
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      );
    },
  );
}

/// Dialog to edit an existing subject's name and keywords.
Future<void> showEditSubjectDialog(BuildContext context, SubjectModel subject) {
  final nameController = TextEditingController(text: subject.name);
  final keywordsController = TextEditingController(
    text: subject.keywords.join(', '),
  );
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Edit subject'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Subject name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: keywordsController,
            decoration: const InputDecoration(
              labelText: 'Keywords (optional)',
              hintText: 'motion, force, velocity',
              helperText: 'Helps PaperPilot recognise this subject later.',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            if (nameController.text.trim().isEmpty) return;
            await dialogContext.read<AppProvider>().updateSubject(
              subject,
              name: nameController.text,
              keywords: keywordsController.text.split(','),
            );
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

/// Result of the subject picker. A null return from [showSubjectPicker]
/// means the user dismissed the sheet without choosing.
class SubjectPick {
  final String? subjectId; // null = Unsorted
  const SubjectPick(this.subjectId);
}

/// Bottom sheet to pick a subject (or Unsorted).
/// Pass [suggestedId]/[suggestedConfidence] to show the AI detection
/// banner from the OCR classifier.
Future<SubjectPick?> showSubjectPicker(
  BuildContext context, {
  String? currentSubjectId,
  String? suggestedId,
  double? suggestedConfidence,
  bool allowCreate = true,
}) {
  return showModalBottomSheet<SubjectPick>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final app = sheetContext.watch<AppProvider>();
      final suggested = app.subjectById(suggestedId);
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  'File under',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              if (suggested != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: AppTheme.heroGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: Colors.white),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'AI detected: ${suggested.name}'
                          '${suggestedConfidence == null ? '' : ' • ${(suggestedConfidence * 100).round()}% sure'}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.chipBackground,
                  child: Icon(Icons.inbox_outlined, color: AppTheme.primary),
                ),
                title: const Text('Unsorted'),
                trailing: currentSubjectId == null
                    ? const Icon(Icons.check, color: AppTheme.primary)
                    : null,
                onTap: () =>
                    Navigator.pop(sheetContext, const SubjectPick(null)),
              ),
              for (final subject in app.subjects)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(subject.colorValue),
                    child: const Icon(Icons.book_outlined, color: Colors.white),
                  ),
                  title: Text(subject.name),
                  subtitle: Text(
                    '${app.documentsForSubject(subject.id).length} files'
                    '${subject.id == suggestedId ? ' • AI suggestion' : ''}',
                  ),
                  trailing: currentSubjectId == subject.id
                      ? const Icon(Icons.check, color: AppTheme.primary)
                      : null,
                  onTap: () =>
                      Navigator.pop(sheetContext, SubjectPick(subject.id)),
                ),
              if (allowCreate)
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppTheme.chipBackground,
                    child: Icon(Icons.add, color: AppTheme.primary),
                  ),
                  title: const Text('New subject'),
                  onTap: () async {
                    final created = await showCreateSubjectDialog(sheetContext);
                    if (created != null && sheetContext.mounted) {
                      Navigator.pop(sheetContext, SubjectPick(created.id));
                    }
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}
