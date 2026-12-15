import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/create_flows.dart';
import '../pdf_tools/pdf_tools_screens.dart';
import '../text_tool/text_tool_screen.dart';

/// Tools dashboard — Editorial Paper style.
/// Honest states: working tools act, in-development tools are
/// clearly labelled and never pretend to work.
class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tools = <(IconData, String, String, bool, VoidCallback?)>[
      (
        Icons.document_scanner_outlined,
        'Scan Document',
        'AI Cam with edge detection, crop and filters',
        true,
        () => scanWithAiCam(context),
      ),
      (
        Icons.image_outlined,
        'Images to PDF',
        'Convert photos into a clean PDF',
        true,
        () => createPdfFromGallery(context),
      ),
      (
        Icons.text_snippet_outlined,
        'Text to PDF',
        'Write text, export a polished PDF',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const TextToolScreen(mode: TextToolMode.pdf),
          ),
        ),
      ),
      (
        Icons.description_outlined,
        'Text to Word',
        'Write text, export a real .docx file',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const TextToolScreen(mode: TextToolMode.word),
          ),
        ),
      ),
      (
        Icons.abc_outlined,
        'OCR — Text Recognition',
        'Extract text from any photo, on-device',
        true,
        () => extractTextFromImage(context),
      ),
      (
        Icons.school_outlined,
        'Auto-Organize',
        'Detects your subjects and files notes for you',
        true,
        () => ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Always on: import, scan or open a document and '
              'PaperPilot detects its subject and type — AI reads '
              'it when keywords are unsure. Every correction '
              'teaches it.',
            ),
          ),
        ),
      ),
      (
        Icons.compress_outlined,
        'Compress PDF',
        'Shrink scanned PDFs — light, medium or strong',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CompressScreen()),
        ),
      ),
      (
        Icons.merge_type_outlined,
        'Merge PDF',
        'Join several PDFs into one, in your order',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MergeScreen()),
        ),
      ),
      (
        Icons.content_cut_outlined,
        'Split PDF',
        'Turn one PDF into single-page PDFs',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SplitScreen()),
        ),
      ),
      (
        Icons.reorder_outlined,
        'Reorder Pages',
        'Drag pages into a new order and save',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PreviewScreen(reorder: true)),
        ),
      ),
      (
        Icons.preview_outlined,
        'PDF Preview',
        'See every page of a PDF, full-screen',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PreviewScreen()),
        ),
      ),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tools',
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: AppTheme.obsidian,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Document tools work offline, on your phone. AI study tools live in the Study tab.',
              style: TextStyle(color: AppTheme.mutedText),
            ),
            const SizedBox(height: 22),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.only(bottom: 20),
                itemCount: tools.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.94,
                ),
                itemBuilder: (context, index) {
                  final tool = tools[index];
                  final working = tool.$4;
                  return InkWell(
                    onTap: tool.$5,
                    borderRadius: BorderRadius.circular(19),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.pureWhite,
                        border: Border.all(color: AppTheme.border),
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: working
                                  ? AppTheme.obsidian
                                  : const Color(0xFFF0EEE7),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              tool.$1,
                              color: working
                                  ? AppTheme.champagne
                                  : AppTheme.mutedText,
                              size: 21,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            tool.$2,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: working
                                  ? AppTheme.obsidian
                                  : AppTheme.mutedText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tool.$3,
                            style: TextStyle(
                              fontSize: 11,
                              color: working
                                  ? AppTheme.goldDark
                                  : AppTheme.mutedText,
                              fontWeight: working
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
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
    );
  }
}
