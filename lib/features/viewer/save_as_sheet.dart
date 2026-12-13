import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/human_error.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/converter_service.dart';

/// "Save as / Export" (v1.10.0): after viewing or editing, save
/// the document in another format — Word → PDF, PDF → Word,
/// anything → text. Uses the universal converter engine; the
/// output lands in the Library (same subject) and can then be
/// shared or saved to the device. [beforeExport] lets an editor
/// flush unsaved edits first, so the export includes them.
Future<void> showSaveAsSheet(
  BuildContext context,
  DocumentModel doc, {
  Future<void> Function()? beforeExport,
}) async {
  final targets = ConverterService.targetsFor(doc);
  if (targets.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          doc.extension == 'doc'
              ? 'Legacy .doc files are not supported yet — open it in '
                    'Word or WPS and save as .docx first.'
              : 'No export formats available for .${doc.extension}.',
        ),
      ),
    );
    return;
  }

  final target = await showModalBottomSheet<ConvertTarget>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.save_as_outlined,
                  color: AppTheme.goldDark,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Save as / Export',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${doc.name} — exported on this device, saved to your '
              'Library. The original stays untouched.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.mutedText, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            for (final t in targets)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_iconFor(t.extension), color: AppTheme.goldDark),
                title: Text(
                  t.label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: t.note == null ? null : Text(t.note!),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => Navigator.pop(sheet, t),
              ),
            if (doc.extension == 'pdf')
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Tip: annotations are included when you export the '
                  'annotated copy saved from Annotate.',
                  style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (target == null || !context.mounted) return;

  final app = context.read<AppProvider>();
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    SnackBar(content: Text('Exporting as ${target.label}…')),
  );
  try {
    if (beforeExport != null) await beforeExport();
    final created = await ConverterService.convert(app, doc, target.extension);
    messenger.hideCurrentSnackBar();
    if (created.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Nothing was exported.')),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(
          created.length == 1
              ? 'Saved ${created.first.name} to your Library.'
              : 'Saved ${created.length} files to your Library.',
        ),
        action: SnackBarAction(
          label: 'Share',
          onPressed: () => _share(created),
        ),
      ),
    );
    if (context.mounted) {
      await _offerNextSteps(context, created);
    }
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          humanError(e, fallback: 'Export failed. That file may be damaged.'),
        ),
      ),
    );
  }
}

IconData _iconFor(String extension) => switch (extension) {
  'pdf' => Icons.picture_as_pdf_outlined,
  'docx' => Icons.description_outlined,
  'txt' || 'md' => Icons.text_snippet_outlined,
  'jpg' || 'jpeg' || 'png' || 'webp' => Icons.image_outlined,
  'xlsx' || 'csv' => Icons.table_chart_outlined,
  _ => Icons.insert_drive_file_outlined,
};

Future<void> _share(List<DocumentModel> docs) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [for (final d in docs) XFile(d.path)],
      text: docs.first.name,
    ),
  );
}

/// After export: Share, Save to device, or just keep it in the
/// Library.
Future<void> _offerNextSteps(
  BuildContext context,
  List<DocumentModel> created,
) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              created.length == 1
                  ? '${created.first.name} is in your Library'
                  : '${created.length} files are in your Library',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.share_outlined,
                color: AppTheme.goldDark,
              ),
              title: const Text(
                'Share',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('WhatsApp, email, Drive and more'),
              onTap: () => Navigator.pop(sheet, 'share'),
            ),
            if (created.length == 1)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.folder_outlined,
                  color: AppTheme.goldDark,
                ),
                title: const Text(
                  'Save to device',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Choose a folder on your phone'),
                onTap: () => Navigator.pop(sheet, 'device'),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.check_circle_outline,
                color: AppTheme.goldDark,
              ),
              title: const Text(
                'Done',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => Navigator.pop(sheet, 'done'),
            ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted || choice == null || choice == 'done') return;
  try {
    if (choice == 'share') {
      await _share(created);
    } else if (choice == 'device') {
      final doc = created.first;
      final bytes = await File(doc.path).readAsBytes();
      final uri = await FilePicker.saveFile(
        fileName: doc.name,
        bytes: bytes,
        mimeType: _mimeFor(doc.extension),
        dialogTitle: 'Save ${doc.name}',
      );
      if (context.mounted && uri != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved ${doc.name} to your device.')),
        );
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            humanError(e, fallback: 'That did not work. Please try again.'),
          ),
        ),
      );
    }
  }
}

String _mimeFor(String extension) => switch (extension) {
  'pdf' => 'application/pdf',
  'docx' =>
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'txt' => 'text/plain',
  'csv' => 'text/csv',
  'jpg' || 'jpeg' => 'image/jpeg',
  'png' => 'image/png',
  'webp' => 'image/webp',
  _ => 'application/octet-stream',
};
