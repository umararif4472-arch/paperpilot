import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:provider/provider.dart';

import '../../core/human_error.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/docx_delta.dart';
import '../../services/docx_rich.dart';
import '../viewer/docx_rich_view.dart';
import '../viewer/save_as_sheet.dart';
import 'text_editor_screen.dart';

/// Rich Word editor (v1.8.0): bold/italic/underline, headings,
/// lists and alignment over the document's real formatting, saved
/// back to a valid .docx in place. Tables and pictures are shown
/// and preserved as-is — table cell editing is honestly labelled
/// as not available yet, never silently dropped.
class DocxEditorScreen extends StatefulWidget {
  final DocumentModel document;
  const DocxEditorScreen({super.key, required this.document});

  @override
  State<DocxEditorScreen> createState() => _DocxEditorScreenState();
}

class _DocxEditorScreenState extends State<DocxEditorScreen> {
  QuillController? _controller;
  Map<String, DocBlock> _embeds = {};
  Object? _error;
  bool _saving = false;
  bool _hasTable = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.document.path).readAsBytes();
      final rich = parseDocxRich(bytes);
      final converted = richDocToDeltaOps(rich);
      _embeds = converted.embeds;
      _hasTable = rich.blocks.any((b) => b is DocTable);
      if (!mounted) return;
      setState(() {
        _controller = QuillController(
          document: Document.fromJson(converted.ops),
          selection: const TextSelection.collapsed(offset: 0),
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// Save edits in place. With [popAfter] false this is the
  /// flush step before a Save As export, so the exported file
  /// includes the edits.
  Future<void> _save({bool popAfter = true}) async {
    final controller = _controller;
    if (controller == null || _saving) return;
    setState(() => _saving = true);
    try {
      final ops = controller.document.toDelta().toJson();
      final rich = deltaOpsToRichDoc(ops, _embeds);
      final bytes = writeDocxRich(rich);
      await File(widget.document.path).writeAsBytes(bytes);
      if (!mounted) return;
      await context.read<AppProvider>().refreshDocument(widget.document);
      if (!mounted || !popAfter) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved with formatting kept.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!popAfter) rethrow;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              humanError(e, fallback: 'Save failed. Please try again.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: AppTheme.ivory,
      appBar: AppBar(
        backgroundColor: AppTheme.obsidian,
        foregroundColor: Colors.white,
        title: Text(
          'Edit · ${widget.document.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton.icon(
            onPressed: _saving
                ? null
                : () => showSaveAsSheet(
                    context,
                    widget.document,
                    beforeExport: () => _save(popAfter: false),
                  ),
            icon: const Icon(Icons.save_as_outlined, color: AppTheme.gold),
            label: const Text(
              'Save as',
              style: TextStyle(color: AppTheme.gold),
            ),
          ),
          TextButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined, color: AppTheme.gold),
            label: Text(
              _saving ? 'Saving…' : 'Save',
              style: const TextStyle(color: AppTheme.gold),
            ),
          ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      humanError(
                        _error!,
                        fallback:
                            'This Word file could not be opened in the '
                            'rich editor. You can still edit its text, '
                            'or go back to the formatted view.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) =>
                              TextEditorScreen(document: widget.document),
                        ),
                      ),
                      child: const Text('Edit as plain text'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Back to formatted view'),
                    ),
                  ],
                ),
              ),
            )
          : controller == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  color: const Color(0xFFF0E9DA),
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Text(
                    _hasTable
                        ? 'Close to Word, not pixel-identical. Tables and '
                              'pictures are kept exactly as they are — table '
                              'cell editing is in development.'
                        : 'Close to Word, not pixel-identical. Formatting '
                              'is kept when you save.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.obsidian,
                    ),
                  ),
                ),
                QuillSimpleToolbar(
                  controller: controller,
                  config: const QuillSimpleToolbarConfig(
                    showFontFamily: false,
                    showFontSize: false,
                    showStrikeThrough: false,
                    showInlineCode: false,
                    showColorButton: false,
                    showBackgroundColorButton: false,
                    showAlignmentButtons: true,
                    showListCheck: false,
                    showCodeBlock: false,
                    showQuote: false,
                    showLink: false,
                    showSearchButton: false,
                    showSubscript: false,
                    showSuperscript: false,
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: QuillEditor.basic(
                    controller: controller,
                    config: QuillEditorConfig(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 40),
                      embedBuilders: [
                        _BlockEmbedBuilder('pp-table', _embeds),
                        _BlockEmbedBuilder('pp-image', _embeds),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Renders a preserved table/picture inside the editor, read-only.
class _BlockEmbedBuilder extends EmbedBuilder {
  final String _key;
  final Map<String, DocBlock> embeds;
  const _BlockEmbedBuilder(this._key, this.embeds);

  @override
  String get key => _key;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final id = embedContext.node.value.data?.toString();
    final block = id == null ? null : embeds[id];
    return switch (block) {
      DocTable t => DocTableView(table: t),
      DocImage im => DocImageView(image: im),
      _ => const SizedBox.shrink(),
    };
  }
}
