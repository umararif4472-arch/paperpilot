import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/animated_import_button.dart';
import '../../core/widgets/create_flows.dart';
import '../../core/widgets/logo.dart';
import '../../core/widgets/rename_document_dialog.dart';
import '../../core/widgets/subject_widgets.dart';
import '../../data/models/document_model.dart';
import '../study/organize_sheet.dart';
import '../viewer/save_as_sheet.dart';
import '../viewer/file_viewer_screens.dart';
import '../../providers/app_provider.dart';

/// Editorial document library: search, subject filters, favorites,
/// grid/list views, share and delete.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _filter = 'all'; // all | unsorted | favorites | subject id
  DocType? _typeFilter;
  String _query = '';
  bool _grid = false;

  List<DocumentModel> _visible(AppProvider app) {
    var docs = switch (_filter) {
      'all' => app.documents,
      'unsorted' => app.documentsForSubject(null),
      'favorites' => app.favorites,
      _ => app.documentsForSubject(_filter),
    };
    if (_typeFilter != null) {
      docs = docs.where((d) => d.docType == _typeFilter).toList();
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      docs = docs
          .where(
            (d) =>
                d.name.toLowerCase().contains(q) ||
                (d.ocrText ?? '').toLowerCase().contains(q),
          )
          .toList();
    }
    return docs;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final docs = _visible(app);
    if (_filter != 'all' &&
        _filter != 'unsorted' &&
        _filter != 'favorites' &&
        app.subjectById(_filter) == null) {
      _filter = 'all';
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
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
                        'Library',
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.obsidian,
                          letterSpacing: -0.5,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Every document, beautifully filed.',
                        style: TextStyle(color: AppTheme.mutedText),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _grid ? 'List view' : 'Grid view',
                  onPressed: () => setState(() => _grid = !_grid),
                  icon: Icon(
                    _grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                    color: AppTheme.obsidian,
                  ),
                ),
                IconButton(
                  tooltip: 'New subject',
                  onPressed: () => showCreateSubjectDialog(context),
                  icon: const Icon(
                    Icons.create_new_folder_outlined,
                    color: AppTheme.obsidian,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: const InputDecoration(
                hintText: 'Search files and scanned text…',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _chip('all', 'All', app.documents.length),
                  _chip('favorites', '★ Favorites', app.favorites.length),
                  _chip('unsorted', 'Unsorted', app.unsortedCount),
                  for (final s in app.subjects)
                    _chip(s.id, s.name, app.documentsForSubject(s.id).length),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All types'),
                      selected: _typeFilter == null,
                      onSelected: (_) => setState(() => _typeFilter = null),
                    ),
                  ),
                  for (final type in DocType.values)
                    if (app.documentsForType(type).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            '${type.sectionLabel} '
                            '(${app.documentsForType(type).length})',
                          ),
                          selected: _typeFilter == type,
                          onSelected: (_) => setState(() => _typeFilter = type),
                        ),
                      ),
                ],
              ),
            ),
            if (app.needsReviewDocuments.isNotEmpty) ...[
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () =>
                    showOrganizeSheet(context, app.needsReviewDocuments.first),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.chipBackground,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_outlined,
                        color: AppTheme.goldDark,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${app.needsReviewDocuments.length} file(s) '
                          'need organizing — tap to confirm subject '
                          'and type.',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.obsidian,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: AppTheme.mutedText,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            AnimatedImportButton(
              onPick: () async {
                final files = await FilePicker.pickFiles(type: FileType.any);
                if (files.isEmpty || files.first.path == null) return null;
                final file = files.first;
                return (path: file.path!, name: file.name);
              },
              onImport: (path, onProgress) async {
                await app.importPdfFile(File(path), onProgress: onProgress);
              },
            ),
            const SizedBox(height: 16),
            if (app.isLoading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (docs.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PaperPilotLogo(size: 62),
                      const SizedBox(height: 16),
                      Text(
                        app.documents.isEmpty
                            ? 'Your library is empty'
                            : 'Nothing matches here',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Scan a document or convert images from Home.',
                        style: TextStyle(
                          color: AppTheme.mutedText,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (_grid)
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.only(bottom: 20),
                  itemCount: docs.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.92,
                  ),
                  itemBuilder: (context, i) => _GridCard(document: docs[i]),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.only(bottom: 20),
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _ListTile(document: docs[i]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String value, String label, int count) {
    final selected = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: selected,
        labelStyle: TextStyle(
          color: selected ? AppTheme.champagne : AppTheme.obsidian,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }
}

Future<void> _open(BuildContext context, DocumentModel doc) async {
  if (await File(doc.path).exists()) {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(doc.path)], text: doc.name),
    );
  }
}

/// Primary tap: the in-app universal viewer (Phase A).
Future<void> _openFile(BuildContext context, DocumentModel doc) async {
  await openDocumentViewer(context, doc);
}

/// Secondary: hand the file to another app on the phone.
Future<void> _openExternally(BuildContext context, DocumentModel doc) async {
  if (await File(doc.path).exists()) {
    await OpenFilex.open(doc.path);
  } else if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('File not found.')));
  }
}

Widget _docMenu(BuildContext context, DocumentModel document) {
  return PopupMenuButton<String>(
    onSelected: (action) async {
      final provider = context.read<AppProvider>();
      if (action == 'move') {
        final pick = await showSubjectPicker(
          context,
          currentSubjectId: document.subjectId,
        );
        if (pick != null) {
          await provider.assignSubject(document, pick.subjectId);
          await provider.learnFromFiling(
            pick.subjectId,
            document.ocrText ?? '',
          );
        }
      } else if (action == 'rename') {
        await showRenameDocumentDialog(context, document);
      } else if (action == 'organize') {
        await showOrganizeSheet(context, document);
      } else if (action == 'convert') {
        await showSaveAsSheet(context, document);
      } else if (action == 'extract') {
        await extractTextFromDocument(context, document);
      } else if (action == 'external') {
        await _openExternally(context, document);
      } else if (action == 'favorite') {
        await provider.toggleFavorite(document);
      } else if (action == 'share') {
        await _open(context, document);
      } else if (action == 'delete') {
        await provider.deleteDocument(document);
      }
    },
    itemBuilder: (_) => [
      if (const {
        'jpg',
        'jpeg',
        'png',
        'webp',
        'pdf',
      }.contains(document.extension))
        const PopupMenuItem(value: 'extract', child: Text('Extract text')),
      const PopupMenuItem(value: 'rename', child: Text('Rename')),
      const PopupMenuItem(value: 'convert', child: Text('Save as / Export…')),
      const PopupMenuItem(
        value: 'external',
        child: Text('Open in another app'),
      ),
      PopupMenuItem(
        value: 'favorite',
        child: Text(
          document.favorite ? 'Remove from favorites' : 'Add to favorites',
        ),
      ),
      const PopupMenuItem(
        value: 'organize',
        child: Text('Organize (subject + type)'),
      ),
      const PopupMenuItem(value: 'move', child: Text('Move to subject')),
      const PopupMenuItem(value: 'share', child: Text('Share')),
      const PopupMenuItem(value: 'delete', child: Text('Delete')),
    ],
  );
}

class _TypeBadge extends StatelessWidget {
  final DocumentModel document;
  final double size;
  const _TypeBadge({required this.document, this.size = 42});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.obsidian,
        borderRadius: BorderRadius.circular(size * 0.26),
      ),
      child: Icon(
        switch (document.extension) {
          'pdf' => Icons.picture_as_pdf_outlined,
          'docx' => Icons.description_outlined,
          'xlsx' => Icons.table_chart_outlined,
          'pptx' => Icons.slideshow_outlined,
          'jpg' || 'jpeg' || 'png' => Icons.image_outlined,
          _ => Icons.article_outlined,
        },
        color: AppTheme.champagne,
        size: size * 0.48,
      ),
    );
  }
}

class _ListTile extends StatelessWidget {
  final DocumentModel document;
  const _ListTile({required this.document});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final subject = app.subjectById(document.subjectId);
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        border: Border.all(color: AppTheme.border),
        borderRadius: BorderRadius.circular(17),
      ),
      child: ListTile(
        leading: _TypeBadge(document: document),
        title: Text(
          document.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${document.docType.label} • ${document.typeLabel} • '
          '${document.formattedSize} • ${document.formattedDate}'
          '${subject == null ? '' : ' • ${subject.name}'}'
          '${document.needsReview ? ' • needs organizing' : ''}',
        ),
        onTap: () => _openFile(context, document),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (document.favorite)
              const Icon(Icons.star_rounded, color: AppTheme.gold, size: 19),
            _docMenu(context, document),
          ],
        ),
      ),
    );
  }
}

class _GridCard extends StatelessWidget {
  final DocumentModel document;
  const _GridCard({required this.document});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final subject = app.subjectById(document.subjectId);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        border: Border.all(color: AppTheme.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: InkWell(
        onTap: () => _openFile(context, document),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _TypeBadge(document: document, size: 46),
                _docMenu(context, document),
              ],
            ),
            const Spacer(),
            Text(
              document.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              '${document.isWord ? 'Word' : 'PDF'} • ${document.formattedSize}\n'
              '${document.formattedDate}'
              '${subject == null ? '' : ' • ${subject.name}'}',
              style: const TextStyle(
                color: AppTheme.mutedText,
                fontSize: 11,
                height: 1.4,
              ),
            ),
            if (document.favorite)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Icon(Icons.star_rounded, color: AppTheme.gold, size: 16),
              ),
          ],
        ),
      ),
    );
  }
}
