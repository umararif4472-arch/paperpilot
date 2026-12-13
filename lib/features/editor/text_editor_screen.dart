import '../../core/human_error.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/file_readers.dart';
import '../../services/file_writers.dart';
import '../viewer/save_as_sheet.dart';

/// Full text editor for the plain-text family (saved in place, in
/// the same format) and BASIC .docx editing: the document's text
/// is edited as plain text and written back as a valid .docx —
/// rich formatting may simplify, and the screen says so.
class TextEditorScreen extends StatefulWidget {
  final DocumentModel document;
  const TextEditorScreen({super.key, required this.document});

  @override
  State<TextEditorScreen> createState() => _TextEditorScreenState();
}

class _TextEditorScreenState extends State<TextEditorScreen> {
  final _controller = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  bool get _isDocx => widget.document.extension == 'docx';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.document.path).readAsBytes();
      _controller.text = _isDocx ? docxToText(bytes) : decodeTextFile(bytes);
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  /// Save edits in place; [popAfter] false flushes before a
  /// Save As export so the export includes the edits.
  Future<void> _save({bool popAfter = true}) async {
    setState(() => _saving = true);
    try {
      final file = File(widget.document.path);
      if (_isDocx) {
        final original = await file.readAsBytes();
        await file.writeAsBytes(rewriteDocxText(original, _controller.text));
      } else {
        await file.writeAsString(_controller.text, encoding: utf8);
      }
      if (!mounted) return;
      await context.read<AppProvider>().refreshDocument(widget.document);
      if (!mounted || !popAfter) {
        if (mounted) setState(() => _saving = false);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved ${widget.document.name} in the same format.'),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!popAfter) {
        if (mounted) setState(() => _saving = false);
        rethrow;
      }
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              humanError(e, fallback: 'Save failed. Please try again.'),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Edit ${widget.document.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _loading || _saving
                ? null
                : () => showSaveAsSheet(
                    context,
                    widget.document,
                    beforeExport: () => _save(popAfter: false),
                  ),
            child: const Text(
              'Save as',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppTheme.goldDark,
              ),
            ),
          ),
          TextButton(
            onPressed: _loading || _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Save',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.goldDark,
                    ),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isDocx)
            Container(
              width: double.infinity,
              color: AppTheme.obsidian,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: const Text(
                'Basic Word editing: text is saved back as .docx — '
                'fonts, colours and layout may simplify.',
                style: TextStyle(
                  color: AppTheme.champagne,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        humanError(
                          _error!,
                          fallback: 'Could not open this file for editing.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.mutedText),
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(18),
                    child: TextField(
                      controller: _controller,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(fontSize: 15, height: 1.55),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Start typing…',
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
