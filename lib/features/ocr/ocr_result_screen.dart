import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/human_error.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/app_provider.dart';
import '../text_tool/text_tool_screen.dart';

/// Shows recognised text with real actions: copy it, save it as a
/// note, or export it as PDF / Word.
class OcrResultScreen extends StatelessWidget {
  final String text;
  final String? error;
  final String? engine;
  const OcrResultScreen({
    super.key,
    required this.text,
    this.error,
    this.engine,
  });

  @override
  Widget build(BuildContext context) {
    final hasText = text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Recognised Text')),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!hasText)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.text_snippet_outlined,
                        size: 52,
                        color: AppTheme.mutedText,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'No readable text found',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          error ??
                              'Tips: use a clear, well-lit photo of printed '
                                  'text, hold the phone straight, and fill '
                                  'the frame with the page. Handwriting is '
                                  'much harder to recognise than print.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.chipBackground,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${text.trim().split(RegExp(r'\s+')).length} words recognised on this device'
                  '${engine == null ? '' : ' • engine: $engine'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.obsidian,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.pureWhite,
                    border: Border.all(color: AppTheme.border),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      text,
                      style: const TextStyle(fontSize: 14.5, height: 1.55),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Text copied.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copy'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final app = context.read<AppProvider>();
                      await app.saveNote(title: 'Scanned text', body: text);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Saved — find it in the Notes tab.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.note_add_outlined, size: 18),
                    label: const Text('Save as note'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await SharePlus.instance.share(ShareParams(text: text));
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                humanError(
                                  e,
                                  fallback: 'Sharing is not available.',
                                ),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('Share'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final app = context.read<AppProvider>();
                      try {
                        final path = await app.newOutputPath(
                          'Extracted text.txt',
                        );
                        await File(path).writeAsString(text);
                        await app.registerExistingFile(path);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Saved as .txt — find it in your Library.',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                humanError(
                                  e,
                                  fallback: 'Could not save the text file.',
                                ),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.text_snippet_outlined, size: 18),
                    label: const Text('Save as .txt'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TextToolScreen(
                          mode: TextToolMode.pdf,
                          initialTitle: 'Scanned text',
                          initialBody: text,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: const Text('Make PDF'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TextToolScreen(
                          mode: TextToolMode.word,
                          initialTitle: 'Scanned text',
                          initialBody: text,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('Make Word'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
