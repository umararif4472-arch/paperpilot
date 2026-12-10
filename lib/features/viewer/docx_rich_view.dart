import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/docx_rich.dart';

/// Formatted Word rendering — headings, styled runs, lists, real
/// tables and images, on an ivory "page" (Editorial Paper).
class RichDocView extends StatelessWidget {
  final RichDoc doc;
  const RichDocView({super.key, required this.doc});

  @override
  Widget build(BuildContext context) {
    var orderedCounter = 0;
    final children = <Widget>[];
    for (final block in doc.blocks) {
      switch (block) {
        case DocParagraph p:
          if (p.list == DocList.ordered) {
            orderedCounter++;
          } else if (p.list == null) {
            orderedCounter = 0;
          }
          children.add(
            DocParagraphView(paragraph: p, orderedIndex: orderedCounter),
          );
        case DocTable t:
          orderedCounter = 0;
          children.add(DocTableView(table: t));
        case DocImage im:
          orderedCounter = 0;
          children.add(DocImageView(image: im));
      }
    }
    return Container(
      color: AppTheme.ivory,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        children: children,
      ),
    );
  }
}

TextStyle runStyle(DocRun run, DocStyle style) {
  final base = switch (style) {
    DocStyle.title => 28.0,
    DocStyle.heading1 => 22.0,
    DocStyle.heading2 => 19.0,
    DocStyle.heading3 => 16.5,
    DocStyle.normal => 15.5,
  };
  final isHeading = style != DocStyle.normal;
  return TextStyle(
    fontSize: run.sizePt != null && !isHeading ? run.sizePt! : base,
    height: 1.5,
    fontWeight: (run.bold || isHeading) ? FontWeight.w700 : FontWeight.w400,
    fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
    decoration: run.underline ? TextDecoration.underline : null,
    color: run.colorArgb != null ? Color(run.colorArgb!) : AppTheme.obsidian,
  );
}

class DocParagraphView extends StatelessWidget {
  final DocParagraph paragraph;
  final int orderedIndex;
  const DocParagraphView({
    super.key,
    required this.paragraph,
    this.orderedIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    final p = paragraph;
    final align = switch (p.align) {
      DocAlign.center => TextAlign.center,
      DocAlign.right => TextAlign.right,
      DocAlign.justify => TextAlign.justify,
      DocAlign.left => TextAlign.left,
    };
    final text = RichText(
      textAlign: align,
      text: TextSpan(
        children: [
          for (final run in p.runs)
            TextSpan(text: run.text, style: runStyle(run, p.style)),
          if (p.runs.isEmpty)
            TextSpan(text: '', style: runStyle(DocRun(''), p.style)),
        ],
      ),
    );
    final topGap = switch (p.style) {
      DocStyle.title => 8.0,
      DocStyle.heading1 => 20.0,
      DocStyle.heading2 => 16.0,
      DocStyle.heading3 => 12.0,
      DocStyle.normal => 4.0,
    };
    if (p.list != null) {
      final marker = p.list == DocList.bullet ? '•' : '$orderedIndex.';
      return Padding(
        padding: EdgeInsets.only(top: topGap, left: 16.0 + p.listLevel * 22),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 26,
              child: Text(
                marker,
                style: const TextStyle(
                  fontSize: 15.5,
                  height: 1.5,
                  color: AppTheme.obsidian,
                ),
              ),
            ),
            Expanded(child: text),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: topGap),
      child: text,
    );
  }
}

class DocTableView extends StatelessWidget {
  final DocTable table;
  const DocTableView({super.key, required this.table});

  @override
  Widget build(BuildContext context) {
    if (table.rows.isEmpty) return const SizedBox.shrink();
    final columns = table.rows
        .map((r) => r.length)
        .fold(0, (a, b) => a > b ? a : b);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Table(
        border: TableBorder.all(color: const Color(0xFFC9C4B8), width: 0.8),
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        children: [
          for (var r = 0; r < table.rows.length; r++)
            TableRow(
              decoration: r == 0
                  ? const BoxDecoration(color: Color(0xFFF0E9DA))
                  : null,
              children: [
                for (var c = 0; c < columns; c++)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: c < table.rows[r].length
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final para in table.rows[r][c])
                                DocParagraphView(paragraph: para),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class DocImageView extends StatelessWidget {
  final DocImage image;
  const DocImageView({super.key, required this.image});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.memory(
          image.bytes,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Text(
            'Picture could not be displayed.',
            style: TextStyle(color: AppTheme.mutedText),
          ),
        ),
      ),
    );
  }
}
