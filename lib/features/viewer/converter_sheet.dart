import '../../core/human_error.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/converter_service.dart';

/// "Convert to…" sheet: lists ONLY the target formats that really
/// work for this file type (the converter matrix), runs the
/// conversion on-device, and registers the output in the library.
Future<void> showConverterSheet(BuildContext context, DocumentModel doc) async {
  final targets = ConverterService.targetsFor(doc);
  if (targets.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No conversions available for .${doc.extension}.'),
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
            Text(
              'Convert ${doc.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 4),
            const Text(
              'Converted on this device. The original stays untouched.',
              style: TextStyle(color: AppTheme.mutedText, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            for (final t in targets)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.swap_horiz_rounded,
                  color: AppTheme.goldDark,
                ),
                title: Text(
                  t.label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: t.note == null ? null : Text(t.note!),
                onTap: () => Navigator.pop(sheet, t),
              ),
          ],
        ),
      ),
    ),
  );
  if (target == null || !context.mounted) return;

  final app = context.read<AppProvider>();
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Converting…')));
  try {
    final created = await ConverterService.convert(app, doc, target.extension);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          created.length == 1
              ? 'Created ${created.first.name} in your library.'
              : 'Created ${created.length} files in your library.',
        ),
      ),
    );
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          humanError(
            e,
            fallback: 'Conversion failed. That file may be damaged.',
          ),
        ),
      ),
    );
  }
}
