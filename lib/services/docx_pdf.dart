import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'docx_rich.dart';

/// Formatted Word → PDF export (v1.10.0): the document's real
/// page size and margins, alignment, sizes, bold/italic/
/// underline, colours, lists, tables and figures — not the old
/// text-only dump. Fonts are the PDF base fonts (Helvetica
/// family), so a document in another typeface substitutes
/// gracefully; layout and formatting carry over.
Future<Uint8List> richDocToPdfBytes(RichDoc doc, {bool compress = true}) async {
  final section = doc.section;
  final pdf = pw.Document(compress: compress);
  var orderedCounter = 0;
  final widgets = <pw.Widget>[];

  pw.TextStyle runStyle(DocRun run, DocParagraph para) {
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
    return pw.TextStyle(
      fontSize: run.sizePt ?? base,
      lineSpacing: ((run.sizePt ?? base) * (para.lineSpacing - 1))
          .clamp(0, 20)
          .toDouble(),
      fontWeight: (run.bold || isHeading)
          ? pw.FontWeight.bold
          : pw.FontWeight.normal,
      fontStyle: run.italic ? pw.FontStyle.italic : pw.FontStyle.normal,
      decoration: run.underline ? pw.TextDecoration.underline : null,
      color: run.colorArgb == null
          ? PdfColors.black
          : PdfColor.fromInt(run.colorArgb!),
    );
  }

  pw.TextAlign alignOf(DocAlign align) => switch (align) {
    DocAlign.center => pw.TextAlign.center,
    DocAlign.right => pw.TextAlign.right,
    DocAlign.justify => pw.TextAlign.justify,
    DocAlign.left => pw.TextAlign.left,
  };

  pw.Widget paragraphWidget(DocParagraph para, int orderedIndex) {
    final rich = pw.RichText(
      textAlign: alignOf(para.align),
      text: pw.TextSpan(
        children: [
          for (final run in para.runs)
            pw.TextSpan(text: run.text, style: runStyle(run, para)),
          if (para.runs.isEmpty)
            pw.TextSpan(text: ' ', style: runStyle(DocRun(''), para)),
        ],
      ),
    );
    pw.Widget body = rich;
    if (para.list != null) {
      final marker = para.list == DocList.bullet ? '•' : '$orderedIndex.';
      body = pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 22,
            child: pw.Text(
              marker,
              style: pw.TextStyle(
                fontSize: para.runs.firstOrNull?.sizePt ?? 11,
              ),
            ),
          ),
          pw.Expanded(child: rich),
        ],
      );
    }
    return pw.Padding(
      padding: pw.EdgeInsets.only(
        top: para.spaceBeforePt,
        bottom: para.spaceAfterPt,
        left:
            para.indentLeftPt +
            (para.list == null ? 0 : 18.0 + para.listLevel * 18),
      ),
      child: body,
    );
  }

  for (final block in doc.blocks) {
    switch (block) {
      case DocParagraph p:
        if (p.list == DocList.ordered) {
          orderedCounter++;
        } else if (p.list == null) {
          orderedCounter = 0;
        }
        widgets.add(paragraphWidget(p, orderedCounter));
      case DocTable t:
        orderedCounter = 0;
        if (t.rows.isEmpty) break;
        final columns = t.rows
            .map((r) => r.length)
            .fold(0, (a, b) => a > b ? a : b);
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey600, width: 0.6),
              children: [
                for (var r = 0; r < t.rows.length; r++)
                  pw.TableRow(
                    decoration: r == 0
                        ? const pw.BoxDecoration(
                            color: PdfColor.fromInt(0xFFF0E9DA),
                          )
                        : null,
                    children: [
                      for (var c = 0; c < columns; c++)
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: c < t.rows[r].length
                              ? pw.Column(
                                  crossAxisAlignment:
                                      pw.CrossAxisAlignment.start,
                                  children: [
                                    for (final para in t.rows[r][c])
                                      paragraphWidget(para, 0),
                                  ],
                                )
                              : pw.SizedBox(),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      case DocImage im:
        orderedCounter = 0;
        final contentW = section.contentWidthPt;
        var width = im.widthPt ?? contentW;
        if (width > contentW) width = contentW;
        final alignment = switch (im.align) {
          DocAlign.center => pw.Alignment.center,
          DocAlign.right => pw.Alignment.centerRight,
          _ => pw.Alignment.centerLeft,
        };
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Align(
              alignment: alignment,
              child: pw.Image(
                pw.MemoryImage(im.bytes),
                width: width,
                height: im.heightPt == null
                    ? null
                    : im.heightPt! * (width / (im.widthPt ?? width)),
                fit: pw.BoxFit.contain,
              ),
            ),
          ),
        );
    }
  }

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat(section.pageWidthPt, section.pageHeightPt),
      margin: pw.EdgeInsets.fromLTRB(
        section.marginLeftPt,
        section.marginTopPt,
        section.marginRightPt,
        section.marginBottomPt,
      ),
      build: (_) => widgets,
    ),
  );
  return pdf.save();
}
