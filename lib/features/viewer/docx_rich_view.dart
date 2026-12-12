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

/// Document-point text style: real Word sizes (11pt body), not
/// reading-view sizes. The page view scales points to the screen.
TextStyle runStyle(DocRun run, DocParagraph para) {
  final base = switch (para.style) {
    DocStyle.title => 28.0,
    DocStyle.subtitle => 14.0,
    DocStyle.heading1 => 16.0,
    DocStyle.heading2 => 13.0,
    DocStyle.heading3 => 12.0,
    DocStyle.normal => 11.0,
  };
  final isHeading =
      para.style != DocStyle.normal && para.style != DocStyle.subtitle;
  return TextStyle(
    fontSize: run.sizePt ?? base,
    height: para.lineSpacing,
    fontWeight: (run.bold || isHeading) ? FontWeight.w700 : FontWeight.w400,
    fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
    decoration: run.underline ? TextDecoration.underline : null,
    color: run.colorArgb != null ? Color(run.colorArgb!) : AppTheme.obsidian,
  );
}

/// The styled span for a paragraph — shared by measurement
/// (pagination) and rendering so they can never disagree.
TextSpan paragraphSpan(DocParagraph para, {bool firstFragment = true}) {
  return TextSpan(
    children: [
      if (firstFragment && para.firstLineIndentPt > 0 && para.list == null)
        WidgetSpan(child: SizedBox(width: para.firstLineIndentPt, height: 1)),
      for (final run in para.runs)
        TextSpan(text: run.text, style: runStyle(run, para)),
      if (para.runs.isEmpty)
        TextSpan(text: '', style: runStyle(DocRun(''), para)),
    ],
  );
}

TextAlign docTextAlign(DocAlign align) => switch (align) {
  DocAlign.center => TextAlign.center,
  DocAlign.right => TextAlign.right,
  DocAlign.justify => TextAlign.justify,
  DocAlign.left => TextAlign.left,
};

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
    final text = RichText(
      textAlign: docTextAlign(p.align),
      text: paragraphSpan(p),
    );
    final topGap = p.spaceBeforePt > 0
        ? p.spaceBeforePt
        : switch (p.style) {
            DocStyle.title => 8.0,
            DocStyle.subtitle => 4.0,
            DocStyle.heading1 => 14.0,
            DocStyle.heading2 => 12.0,
            DocStyle.heading3 => 10.0,
            DocStyle.normal => 2.0,
          };
    if (p.list != null) {
      final marker = p.list == DocList.bullet ? '•' : '$orderedIndex.';
      return Padding(
        padding: EdgeInsets.only(top: topGap, left: 18.0 + p.listLevel * 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 22,
              child: Text(
                marker,
                style: TextStyle(
                  fontSize: p.runs.firstOrNull?.sizePt ?? 11,
                  height: p.lineSpacing,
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
