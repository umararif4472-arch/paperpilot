import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tools = <(IconData, String, String, bool)>[
      (Icons.image_outlined, 'Images to PDF', 'Available now', true),
      (
        Icons.document_scanner_outlined,
        'Document Scanner',
        'Coming soon',
        false,
      ),
      (Icons.compress_rounded, 'PDF Compression', 'Coming soon', false),
      (Icons.merge_type_rounded, 'Merge PDFs', 'Coming soon', false),
      (Icons.content_cut_rounded, 'Split PDF', 'Coming soon', false),
      (
        Icons.school_outlined,
        'Auto-Organize Notes',
        'Subjects you create, filed automatically — coming soon',
        false,
      ),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'PDF Tools',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: AppTheme.dark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Everything you need for your documents.',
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
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (context, index) {
                  final tool = tools[index];
                  return Container(
                    padding: const EdgeInsets.all(17),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(19),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(tool.$1, color: AppTheme.primary, size: 30),
                        const SizedBox(height: 13),
                        Text(
                          tool.$2,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          tool.$3,
                          style: TextStyle(
                            fontSize: 11,
                            color: tool.$4
                                ? Colors.green
                                : AppTheme.secondaryText,
                          ),
                        ),
                      ],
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
