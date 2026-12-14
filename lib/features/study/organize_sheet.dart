import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';

/// One-tap confirm/correct for auto-organize: pick the subject
/// and the document type. Corrections teach the classifiers.
Future<void> showOrganizeSheet(BuildContext context, DocumentModel doc) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _OrganizeSheet(document: doc),
  );
}

class _OrganizeSheet extends StatefulWidget {
  final DocumentModel document;
  const _OrganizeSheet({required this.document});

  @override
  State<_OrganizeSheet> createState() => _OrganizeSheetState();
}

class _OrganizeSheetState extends State<_OrganizeSheet> {
  late String? _subjectId = widget.document.subjectId;
  late DocType _type = widget.document.docType;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Organize',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppTheme.obsidian,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.document.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.mutedText, fontSize: 13),
            ),
            const SizedBox(height: 16),
            const Text(
              'SUBJECT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppTheme.mutedText,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Unsorted'),
                  selected: _subjectId == null,
                  onSelected: (_) => setState(() => _subjectId = null),
                ),
                for (final s in app.subjects)
                  ChoiceChip(
                    label: Text(s.name),
                    selected: _subjectId == s.id,
                    onSelected: (_) => setState(() => _subjectId = s.id),
                  ),
              ],
            ),
            if (app.subjects.isEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Create your subjects in Settings → My Subjects, then '
                'PaperPilot files new documents under them automatically.',
                style: TextStyle(color: AppTheme.mutedText, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 18),
            const Text(
              'TYPE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppTheme.mutedText,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in DocType.values)
                  ChoiceChip(
                    label: Text(type.label),
                    selected: _type == type,
                    onSelected: (_) => setState(() => _type = type),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  await context.read<AppProvider>().organizeDocument(
                    widget.document,
                    subjectId: _subjectId,
                    type: _type,
                  );
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('File it here'),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'PaperPilot learns from your corrections, so the next '
              'similar file is organized automatically.',
              style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
