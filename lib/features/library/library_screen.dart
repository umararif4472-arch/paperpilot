import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/subject_widgets.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';

/// Library with user-created subject folders.
/// Filter values: 'all', 'unsorted', or a subject id.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _filter = 'all';
  String _query = '';

  List<DocumentModel> _visible(AppProvider app) {
    var docs = switch (_filter) {
      'all' => app.documents,
      'unsorted' => app.documentsForSubject(null),
      _ => app.documentsForSubject(_filter),
    };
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
    // If the selected subject was deleted, fall back to All.
    if (_filter != 'all' &&
        _filter != 'unsorted' &&
        app.subjectById(_filter) == null) {
      _filter = 'all';
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(22),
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
                        'My Documents',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.dark,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Your documents, stored on this device.',
                        style: TextStyle(color: AppTheme.secondaryText),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'New subject',
                  onPressed: () => showCreateSubjectDialog(context),
                  icon: const Icon(Icons.create_new_folder_outlined),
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
                  _filterChip('all', 'All', app.documents.length),
                  _filterChip('unsorted', 'Unsorted', app.unsortedCount),
                  for (final s in app.subjects)
                    _filterChip(
                      s.id,
                      s.name,
                      app.documentsForSubject(s.id).length,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (app.isLoading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (docs.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.folder_open_rounded,
                        size: 55,
                        color: AppTheme.secondaryText,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        app.documents.isEmpty
                            ? 'Your library is empty'
                            : 'Nothing filed here yet',
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Create your first PDF from Home.',
                        style: TextStyle(
                          color: AppTheme.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      _DocumentTile(document: docs[index]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String value, String label, int count) {
    final selected = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: selected,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  final DocumentModel document;
  const _DocumentTile({required this.document});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final subject = app.subjectById(document.subjectId);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: subject == null
              ? (document.isWord
                    ? const Color(0xFFE3EFFB)
                    : AppTheme.chipBackground)
              : Color(subject.colorValue),
          child: Icon(
            document.isWord ? Icons.description : Icons.picture_as_pdf,
            color: subject == null
                ? (document.isWord ? const Color(0xFF185ABD) : AppTheme.primary)
                : Colors.white,
          ),
        ),
        title: Text(
          document.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${document.isWord ? 'Word' : 'PDF'} • '
          '${document.formattedSize} • ${document.formattedDate}'
          '${subject == null ? '' : ' • ${subject.name}'}',
        ),
        onTap: () async {
          if (await File(document.path).exists()) {
            await OpenFilex.open(document.path);
          } else if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('File not found.')));
          }
        },
        trailing: PopupMenuButton<String>(
          onSelected: (action) async {
            if (action == 'move') {
              final pick = await showSubjectPicker(
                context,
                currentSubjectId: document.subjectId,
              );
              if (pick != null && context.mounted) {
                final provider = context.read<AppProvider>();
                await provider.assignSubject(document, pick.subjectId);
                await provider.learnFromFiling(
                  pick.subjectId,
                  document.ocrText ?? '',
                );
              }
            } else if (action == 'delete') {
              if (context.mounted) {
                await context.read<AppProvider>().deleteDocument(document);
              }
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'move', child: Text('Move to subject')),
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ),
    );
  }
}
