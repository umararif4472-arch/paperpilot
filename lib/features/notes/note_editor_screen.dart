import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/subject_widgets.dart';
import '../../data/models/note_model.dart';
import '../../providers/app_provider.dart';
import '../text_tool/text_tool_screen.dart';

class NoteEditorScreen extends StatefulWidget {
  final NoteModel? note;
  const NoteEditorScreen({super.key, this.note});

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late final TextEditingController _title = TextEditingController(
    text: widget.note?.title ?? '',
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.note?.body ?? '',
  );
  String? _subjectId;

  @override
  void initState() {
    super.initState();
    _subjectId = widget.note?.subjectId;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty && _body.text.trim().isEmpty) {
      Navigator.pop(context);
      return;
    }
    await context.read<AppProvider>().saveNote(
      id: widget.note?.id,
      title: _title.text,
      body: _body.text,
      subjectId: _subjectId,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final subject = app.subjectById(_subjectId);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.note == null ? 'New note' : 'Edit note'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Export',
            icon: const Icon(Icons.ios_share_outlined),
            onSelected: (mode) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TextToolScreen(
                    mode: mode == 'word' ? TextToolMode.word : TextToolMode.pdf,
                    initialTitle: _title.text,
                    initialBody: _body.text,
                    initialSubjectId: _subjectId,
                  ),
                ),
              );
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'pdf', child: Text('Export as PDF')),
              PopupMenuItem(value: 'word', child: Text('Export as Word')),
            ],
          ),
          IconButton(
            tooltip: 'Save note',
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(
                hintText: 'Note title',
                border: InputBorder.none,
                filled: false,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: subject == null
                    ? AppTheme.chipBackground
                    : Color(subject.colorValue),
                child: Icon(
                  Icons.book_outlined,
                  color: subject == null ? AppTheme.primary : Colors.white,
                  size: 18,
                ),
              ),
              title: Text(subject?.name ?? 'Unsorted'),
              subtitle: const Text('Organise this note under a subject'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final pick = await showSubjectPicker(
                  context,
                  currentSubjectId: _subjectId,
                );
                if (pick != null) setState(() => _subjectId = pick.subjectId);
              },
            ),
            const Divider(),
            Expanded(
              child: TextField(
                controller: _body,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Start writing…',
                  border: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
