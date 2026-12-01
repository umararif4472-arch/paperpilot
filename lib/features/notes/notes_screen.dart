import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/note_model.dart';
import '../../providers/app_provider.dart';
import 'note_editor_screen.dart';

/// Notes organizer: quick text notes filed under user-created
/// subjects, with search and pinning.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  String _filter = 'all';
  String _query = '';

  List<NoteModel> _visible(AppProvider app) {
    var notes = switch (_filter) {
      'all' => app.notes,
      'unsorted' => app.notesForSubject(null),
      _ => app.notesForSubject(_filter),
    };
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      notes = notes
          .where(
            (n) =>
                n.title.toLowerCase().contains(q) ||
                n.body.toLowerCase().contains(q),
          )
          .toList();
    }
    return notes;
  }

  void _openEditor([NoteModel? note]) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NoteEditorScreen(note: note)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final notes = _visible(app);
    if (_filter != 'all' &&
        _filter != 'unsorted' &&
        app.subjectById(_filter) == null) {
      _filter = 'all';
    }
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openEditor(),
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.edit_note_rounded),
          label: const Text('New note'),
        ),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Notes Organizer',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.dark,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Quick notes, organised by your subjects.',
                style: TextStyle(color: AppTheme.secondaryText),
              ),
              const SizedBox(height: 18),
              TextField(
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Search notes…',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _chip('all', 'All', app.notes.length),
                    _chip(
                      'unsorted',
                      'Unsorted',
                      app.notesForSubject(null).length,
                    ),
                    for (final s in app.subjects)
                      _chip(s.id, s.name, app.notesForSubject(s.id).length),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (notes.isEmpty)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.note_alt_outlined,
                          size: 55,
                          color: AppTheme.secondaryText,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          app.notes.isEmpty
                              ? 'No notes yet'
                              : 'No notes match here',
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Tap New note to write your first one.',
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
                    padding: const EdgeInsets.only(bottom: 90),
                    itemCount: notes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final note = notes[index];
                      final subject = app.subjectById(note.subjectId);
                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: subject == null
                                ? AppTheme.chipBackground
                                : Color(subject.colorValue),
                            child: Icon(
                              note.pinned
                                  ? Icons.push_pin
                                  : Icons.note_alt_outlined,
                              color: subject == null
                                  ? AppTheme.primary
                                  : Colors.white,
                              size: 19,
                            ),
                          ),
                          title: Text(
                            note.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${note.preview}\n'
                            '${subject?.name ?? 'Unsorted'} • '
                            '${note.updatedAt.day}/${note.updatedAt.month}/${note.updatedAt.year}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isThreeLine: true,
                          onTap: () => _openEditor(note),
                          trailing: PopupMenuButton<String>(
                            onSelected: (action) async {
                              final provider = context.read<AppProvider>();
                              if (action == 'pin') {
                                await provider.togglePinNote(note);
                              } else if (action == 'delete') {
                                await provider.deleteNote(note);
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'pin',
                                child: Text(
                                  note.pinned ? 'Unpin' : 'Pin to top',
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String value, String label, int count) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: _filter == value,
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }
}
