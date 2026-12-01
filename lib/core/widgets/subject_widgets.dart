import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/subject_model.dart';
import '../../providers/app_provider.dart';
import '../theme/app_theme.dart';

/// Dialog to create a user subject. Returns the created subject, or null.
/// Keywords are optional comma-separated words that will seed the
/// on-device subject detection in Milestone 3.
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

/// Bottom sheet to pick a subject (or Unsorted). Returns the subject id,
/// or null for Unsorted. Use [allowCreate] to offer "+ New subject".
Future<String?> showSubjectPicker(
  BuildContext context, {
  String? currentSubjectId,
  bool allowCreate = true,
}) {
  return showModalBottomSheet<String?>(
    context: context,
    builder: (sheetContext) {
      final app = sheetContext.watch<AppProvider>();
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'File under',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
              onTap: () => Navigator.pop(sheetContext, null),
            ),
            for (final subject in app.subjects)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(subject.colorValue),
                  child: const Icon(Icons.book_outlined, color: Colors.white),
                ),
                title: Text(subject.name),
                subtitle: Text(
                  '${app.documentsForSubject(subject.id).length} files',
                ),
                trailing: currentSubjectId == subject.id
                    ? const Icon(Icons.check, color: AppTheme.primary)
                    : null,
                onTap: () => Navigator.pop(sheetContext, subject.id),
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
                    Navigator.pop(sheetContext, created.id);
                  }
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
