import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../services/docx_rich.dart';
import 'docx_rich_view.dart';

/// WPS-grade page layout (v1.9.0): flow the document's blocks
/// into real pages — the size and margins the document itself
/// declares (w:sectPr), paragraphs split at line boundaries,
/// tables split by rows, figures at their authored size.
///
/// Everything is measured in document points with the same spans
/// the renderer draws, so measurement and rendering agree.

sealed class PageFragment {
  /// Height this fragment occupies on its page, in points
  /// (including paragraph spacing that applies on this page).
  double get heightPt;
}

class ParaFragment extends PageFragment {
  final DocParagraph para;
  final int orderedIndex;
  final bool isFirst;
  final bool isLast;

  /// Space-before actually applied (suppressed at a page top,
  /// like Word/WPS).
  final double appliedSpaceBeforePt;
  final double linesHeightPt;

  ParaFragment(
    this.para, {
    required this.orderedIndex,
    required this.isFirst,
    required this.isLast,
    required this.appliedSpaceBeforePt,
    required this.linesHeightPt,
  });

  @override
  double get heightPt =>
      appliedSpaceBeforePt + linesHeightPt + (isLast ? para.spaceAfterPt : 0);
}

class TableFragment extends PageFragment {
  final DocTable table;
  final int startRow;
  final int endRow; // exclusive
  final List<double> rowHeightsPt;

  TableFragment(
    this.table, {
    required this.startRow,
    required this.endRow,
    required this.rowHeightsPt,
  });

  @override
  double get heightPt =>
      rowHeightsPt.sublist(startRow, endRow).fold(0.0, (a, b) => a + b);
}

class ImageFragment extends PageFragment {
  final DocImage image;
  final double widthPt;
  @override
  final double heightPt;

  ImageFragment(this.image, {required this.widthPt, required this.heightPt});
}

class DocPage {
  final List<PageFragment> fragments = [];
  double usedPt = 0;
}

/// Width reserved for a list marker + level indent, in points.
/// Must match the renderer.
double listIndentPt(DocParagraph para) =>
    para.list == null ? 0 : 18.0 + para.listLevel * 18 + 22;

double paraTextWidthPt(DocParagraph para, double contentWidthPt) =>
    (contentWidthPt - para.indentLeftPt - listIndentPt(para)).clamp(
      40.0,
      contentWidthPt,
    );

TextPainter _painter(DocParagraph para, double widthPt, {bool first = true}) {
  final painter = TextPainter(
    text: paragraphSpan(para, firstFragment: first),
    textAlign: docTextAlign(para.align),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: widthPt);
  return painter;
}

/// Slice runs to the character range [start, end).
List<DocRun> _sliceRuns(List<DocRun> runs, int start, int end) {
  final out = <DocRun>[];
  var offset = 0;
  for (final run in runs) {
    final runStart = offset;
    final runEnd = offset + run.text.length;
    offset = runEnd;
    if (runEnd <= start || runStart >= end) continue;
    final from = (start - runStart).clamp(0, run.text.length);
    final to = (end - runStart).clamp(0, run.text.length);
    if (to > from) {
      out.add(
        DocRun(
          run.text.substring(from, to),
          bold: run.bold,
          italic: run.italic,
          underline: run.underline,
          sizePt: run.sizePt,
          colorArgb: run.colorArgb,
        ),
      );
    }
  }
  return out;
}

DocParagraph _paraSlice(DocParagraph para, int start, int end) {
  return DocParagraph(
    runs: _sliceRuns(para.runs, start, end),
    style: para.style,
    align: para.align,
    list: para.list,
    listLevel: para.listLevel,
    spaceBeforePt: para.spaceBeforePt,
    spaceAfterPt: para.spaceAfterPt,
    lineSpacing: para.lineSpacing,
    indentLeftPt: para.indentLeftPt,
    firstLineIndentPt: para.firstLineIndentPt,
  );
}

/// Flow [doc] into pages. [imageSizes] carries intrinsic pixel
/// sizes for images without an authored extent.
List<DocPage> paginateDoc(
  RichDoc doc, {
  Map<DocImage, ui.Size> imageSizes = const {},
}) {
  final section = doc.section;
  final contentW = section.contentWidthPt;
  final contentH = section.contentHeightPt;
  final pages = <DocPage>[DocPage()];
  var orderedCounter = 0;

  DocPage cur() => pages.last;
  double remaining() => contentH - cur().usedPt;

  void newPage() => pages.add(DocPage());

  void addFragment(PageFragment fragment) {
    cur().fragments.add(fragment);
    cur().usedPt += fragment.heightPt;
  }

  void addParagraph(DocParagraph para, int orderedIndex) {
    var rest = para;
    var isFirst = true;
    while (true) {
      final width = paraTextWidthPt(rest, contentW);
      final painter = _painter(rest, width, first: isFirst);
      final lines = painter.computeLineMetrics();
      final lineHeights = [for (final l in lines) l.height];
      final linesTotal = lineHeights.fold(0.0, (a, b) => a + b);
      final spaceBefore = cur().fragments.isEmpty ? 0.0 : rest.spaceBeforePt;
      final needed =
          (isFirst ? spaceBefore : 0) + linesTotal + rest.spaceAfterPt;

      if (needed <= remaining() ||
          cur().fragments.isEmpty && needed <= contentH) {
        addFragment(
          ParaFragment(
            rest,
            orderedIndex: orderedIndex,
            isFirst: isFirst,
            isLast: true,
            appliedSpaceBeforePt: isFirst ? spaceBefore : 0,
            linesHeightPt: linesTotal,
          ),
        );
        return;
      }

      // Doesn't fit here. Split at a line boundary if at least
      // two lines stay and two move (widow/orphan control), or
      // the paragraph is taller than a whole page.
      final availForLines = remaining() - (isFirst ? spaceBefore : 0);
      var fitLines = 0;
      var acc = 0.0;
      while (fitLines < lineHeights.length &&
          acc + lineHeights[fitLines] <= availForLines) {
        acc += lineHeights[fitLines];
        fitLines++;
      }
      final tallerThanPage = linesTotal + rest.spaceAfterPt > contentH;
      final canSplit =
          fitLines >= 2 &&
          (lineHeights.length - fitLines >= 2 || tallerThanPage) &&
          fitLines < lineHeights.length;
      if (!canSplit) {
        if (cur().fragments.isEmpty) {
          // Single fragment taller than the page: place it anyway
          // rather than loop forever.
          addFragment(
            ParaFragment(
              rest,
              orderedIndex: orderedIndex,
              isFirst: isFirst,
              isLast: true,
              appliedSpaceBeforePt: isFirst ? spaceBefore : 0,
              linesHeightPt: linesTotal,
            ),
          );
          return;
        }
        newPage();
        continue;
      }

      final yBoundary = lineHeights.take(fitLines).fold(0.0, (a, b) => a + b);
      var charOffset = painter
          .getPositionForOffset(Offset(width, yBoundary - 0.5))
          .offset;
      final totalChars = rest.text.length;
      if (charOffset <= 0 || charOffset >= totalChars) {
        // Measurement disagreement — fall back to moving whole.
        if (cur().fragments.isEmpty) {
          addFragment(
            ParaFragment(
              rest,
              orderedIndex: orderedIndex,
              isFirst: isFirst,
              isLast: true,
              appliedSpaceBeforePt: isFirst ? spaceBefore : 0,
              linesHeightPt: linesTotal,
            ),
          );
          return;
        }
        newPage();
        continue;
      }
      // Don't leave the split mid-word if a space is right there.
      final head = _paraSlice(rest, 0, charOffset);
      addFragment(
        ParaFragment(
          head,
          orderedIndex: orderedIndex,
          isFirst: isFirst,
          isLast: false,
          appliedSpaceBeforePt: isFirst ? spaceBefore : 0,
          linesHeightPt: acc,
        ),
      );
      rest = _paraSlice(rest, charOffset, totalChars);
      isFirst = false;
      newPage();
    }
  }

  double measureParaHeight(DocParagraph para, double widthPt) {
    final painter = _painter(para, widthPt);
    return para.spaceBeforePt + painter.height + para.spaceAfterPt;
  }

  void addTable(DocTable table) {
    if (table.rows.isEmpty) return;
    final columns = table.rows
        .map((r) => r.length)
        .fold(0, (a, b) => a > b ? a : b);
    if (columns == 0) return;
    final colWidth = contentW / columns;
    final rowHeights = <double>[];
    for (final row in table.rows) {
      var rowHeight = 0.0;
      for (var c = 0; c < columns; c++) {
        if (c >= row.length) continue;
        var cellHeight = 8.0; // vertical cell padding
        for (final para in row[c]) {
          cellHeight += measureParaHeight(para, colWidth - 12);
        }
        if (cellHeight > rowHeight) rowHeight = cellHeight;
      }
      rowHeights.add(rowHeight);
    }

    var start = 0;
    while (start < table.rows.length) {
      var end = start;
      var acc = 0.0;
      while (end < table.rows.length && acc + rowHeights[end] <= remaining()) {
        acc += rowHeights[end];
        end++;
      }
      if (end == start) {
        if (cur().fragments.isEmpty) {
          end = start + 1; // oversized row: place it anyway
        } else {
          newPage();
          continue;
        }
      }
      addFragment(
        TableFragment(
          table,
          startRow: start,
          endRow: end,
          rowHeightsPt: rowHeights,
        ),
      );
      start = end;
      if (start < table.rows.length) newPage();
    }
  }

  void addImage(DocImage image) {
    final intrinsic = imageSizes[image];
    var width = image.widthPt ?? intrinsic?.width ?? contentW;
    if (width > contentW) width = contentW;
    double height;
    if (image.widthPt != null && image.heightPt != null) {
      height = image.heightPt! * (width / image.widthPt!);
    } else if (intrinsic != null && intrinsic.width > 0) {
      height = width * intrinsic.height / intrinsic.width;
    } else {
      height = width * 0.75;
    }
    if (height > contentH) {
      width *= contentH / height;
      height = contentH;
    }
    const gap = 6.0;
    if (height + gap > remaining() && cur().fragments.isNotEmpty) {
      newPage();
    }
    addFragment(ImageFragment(image, widthPt: width, heightPt: height + gap));
  }

  for (final block in doc.blocks) {
    switch (block) {
      case DocParagraph p:
        if (p.list == DocList.ordered) {
          orderedCounter++;
        } else if (p.list == null) {
          orderedCounter = 0;
        }
        addParagraph(p, orderedCounter);
      case DocTable t:
        orderedCounter = 0;
        addTable(t);
      case DocImage im:
        orderedCounter = 0;
        addImage(im);
    }
  }

  // Drop a trailing empty page (can happen after a final split).
  if (pages.length > 1 && pages.last.fragments.isEmpty) {
    pages.removeLast();
  }
  return pages;
}
