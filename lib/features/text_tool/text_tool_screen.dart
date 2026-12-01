import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/subject_widgets.dart';
import '../../providers/app_provider.dart';

enum TextToolMode { pdf, word }

/// Write or paste text and export it as a real PDF or Word (.docx) file.
class TextToolScreen extends StatefulWidget {
  final TextToolMode mode;
  final String? initialTitle;
  final String? initialBody;
  final String? initialSubjectId;

  const TextToolScreen({
    super.key,
    required this.mode,
    this.initialTitle,
    this.initialBody,
    this.initialSubjectId,
  });

  @override
  State<TextToolScreen> createState() => _TextToolScreenState();
}

class _TextToolScreenState extends State<TextToolScreen> {
  late final TextEditingController _title = TextEditingController(
    text: widget.initialTitle ?? '',
  );
  late final TextEditingController _body = TextEditingController(
    text: widget.initialBody ?? '',
  );
  String? _subjectId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _subjectId = widget.initialSubjectId;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  bool get _isWord => widget.mode == TextToolMode.word;

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a title and some text first.')),
      );
      return;
    }
    setState(() => _saving = true);
    final app = context.read<AppProvider>();
    try {
      final doc = _isWord
          ? await app.createWordFromText(
              title: _title.text,
              body: _body.text,
              subjectId: _subjectId,
            )
          : await app.createPdfFromText(
              title: _title.text,
              body: _body.text,
              subjectId: _subjectId,
            );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${doc.name} saved to Files.')));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not save: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final subject = app.subjectById(_subjectId);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isWord ? 'Text to Word' : 'Text to PDF'),
        actions: [
          IconButton(
            tooltip: 'Save',
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: _isWord
                    ? const LinearGradient(
                        colors: [Color(0xFF2B7CD3), Color(0xFF185ABD)],
                      )
                    : AppTheme.heroGradient,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Icon(
                    _isWord
                        ? Icons.description_rounded
                        : Icons.picture_as_pdf_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _isWord
                          ? 'Creates a real .docx file that opens in Word and Google Docs.'
                          : 'Creates a clean, multi-page PDF from your text.',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'e.g. Chapter 4 — Important Questions',
              ),
            ),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: subject == null
                    ? AppTheme.chipBackground
                    : Color(subject.colorValue),
                child: Icon(
                  Icons.book_outlined,
                  color: subject == null ? AppTheme.primary : Colors.white,
                ),
              ),
              title: Text(subject?.name ?? 'Unsorted'),
              subtitle: const Text('File this document under a subject'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final pick = await showSubjectPicker(
                  context,
                  currentSubjectId: _subjectId,
                );
                if (pick != null) setState(() => _subjectId = pick.subjectId);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _body,
              minLines: 12,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Your text',
                hintText: 'Type or paste your notes here…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: Icon(_isWord ? Icons.description : Icons.picture_as_pdf),
              label: Text(_isWord ? 'Create Word file' : 'Create PDF'),
            ),
          ],
        ),
      ),
    );
  }
}
