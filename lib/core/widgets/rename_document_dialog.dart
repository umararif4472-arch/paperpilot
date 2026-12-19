import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/document_rename.dart';
import '../human_error.dart';

/// Rename dialog shared by Library and Home (v1.13.2). Prefilled
/// with the current name stem; the extension is shown as a fixed
/// suffix and always preserved. Validation errors stay in the
/// dialog so the user can fix the name without reopening it.
Future<void> showRenameDocumentDialog(
  BuildContext context,
  DocumentModel document,
) async {
  final controller = TextEditingController(
    text: DocumentRename.stemOf(document.name),
  );
  final ext = DocumentRename.extensionOf(document.name);
  String? error;
  final renamed = await showDialog<DocumentModel>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        Future<void> submit() async {
          try {
            // Validate first so bad names never reach the disk.
            DocumentRename.validatedFileName(document.name, controller.text);
          } catch (e) {
            setState(() => error = humanError(e));
            return;
          }
          try {
            final updated = await dialogContext
                .read<AppProvider>()
                .renameDocument(document, controller.text);
            if (dialogContext.mounted) Navigator.pop(dialogContext, updated);
          } catch (e) {
            setState(() => error = humanError(e));
          }
        }

        return AlertDialog(
          title: const Text('Rename'),
          content: TextField(
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => submit(),
            onChanged: (_) {
              if (error != null) setState(() => error = null);
            },
            decoration: InputDecoration(
              labelText: 'File name',
              suffixText: ext.isEmpty ? null : ext,
              errorText: error,
              helperText: ext.isEmpty
                  ? null
                  : 'The $ext extension stays the same.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Rename')),
          ],
        );
      },
    ),
  );
  controller.dispose();
  if (renamed != null && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Renamed to ${renamed.name}')));
  }
}
