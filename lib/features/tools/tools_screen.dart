import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/create_flows.dart';
import '../text_tool/text_tool_screen.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tools = <(IconData, String, String, bool, VoidCallback?)>[
      (
        Icons.document_scanner_rounded,
        'AI Cam Scanner',
        'Edge detect, crop, auto-file by subject',
        true,
        () => scanWithAiCam(context),
      ),
      (
        Icons.image_outlined,
        'Images to PDF',
        'Convert photos into a PDF',
        true,
        () => createPdfFromGallery(context),
      ),
      (
        Icons.text_snippet_outlined,
        'Text to PDF',
        'Write text, get a clean PDF',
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
        'Write text, get a .docx file',
        true,
        () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const TextToolScreen(mode: TextToolMode.word),
          ),
        ),
      ),
      (
        Icons.abc_rounded,
        'Image to Text',
        'Extract text from a photo (OCR)',
        true,
        () => extractTextFromImage(context),
      ),
      (
        Icons.school_outlined,
        'Auto-Organize',
        'Learns your subjects from every filing',
        true,
        () => ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Always on: scan or convert, and PaperPilot suggests the '
              'subject. Every choice you make teaches it.',
            ),
          ),
        ),
      ),
      (Icons.compress_rounded, 'PDF Compression', 'Coming soon', false, null),
      (Icons.merge_type_rounded, 'Merge PDFs', 'Coming soon', false, null),
      (Icons.content_cut_rounded, 'Split PDF', 'Coming soon', false, null),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'All Tools',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: AppTheme.dark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Everything works offline, on your phone.',
              style: TextStyle(color: AppTheme.secondaryText),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: GridView.builder(
                itemCount: tools.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 13,
                  mainAxisSpacing: 13,
                  childAspectRatio: 0.98,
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
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            backgroundColor: working
                                ? AppTheme.chipBackground
                                : const Color(0xFFF0F0F4),
                            child: Icon(
                              tool.$1,
                              color: working
                                  ? AppTheme.primary
                                  : AppTheme.secondaryText,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            tool.$2,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tool.$3,
                            style: TextStyle(
                              fontSize: 11,
                              color: working
                                  ? AppTheme.teal
                                  : AppTheme.secondaryText,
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
