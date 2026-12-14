import 'dart:convert';
import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/models/document_model.dart';
import '../providers/app_provider.dart';
import 'ai_cam_service.dart';
import 'file_readers.dart';
import 'docx_pdf.dart';
import 'docx_rich.dart';
import 'file_writers.dart';
import 'pdf_ops_service.dart';

/// One conversion target offered for a source file. The UI only
/// ever shows targets from [ConverterService.targetsFor] — if a
/// conversion is not in the matrix, it is not offered, so nothing
/// can silently fail or fake an output.
class ConvertTarget {
  final String extension;
  final String label;
  final String? note;
  const ConvertTarget(this.extension, this.label, {this.note});
}

/// Universal converter (Phase D). Everything runs on-device with
/// the free stack. Outputs are new files in the library; the
/// source is never modified.
class ConverterService {
  static List<ConvertTarget> targetsFor(DocumentModel doc) {
    switch (doc.extension) {
      case 'jpg':
      case 'jpeg':
        return const [
          ConvertTarget('png', 'PNG'),
          ConvertTarget('webp', 'WebP'),
          ConvertTarget('pdf', 'PDF'),
        ];
      case 'png':
        return const [
          ConvertTarget('jpg', 'JPG'),
          ConvertTarget('webp', 'WebP'),
          ConvertTarget('pdf', 'PDF'),
        ];
      case 'webp':
        return const [
          ConvertTarget('jpg', 'JPG'),
          ConvertTarget('png', 'PNG'),
          ConvertTarget('pdf', 'PDF'),
        ];
      case 'pdf':
        return const [
          ConvertTarget(
            'docx',
            'Word (.docx)',
            note:
                'Text reconstruction read by OCR — layout is not '
                'pixel-perfect; scanned pages are read automatically',
          ),
          ConvertTarget(
            'txt',
            'Text (.txt)',
            note: 'Text read by OCR from every page',
          ),
          ConvertTarget('pdf', 'PDF (copy)'),
          ConvertTarget('jpg', 'JPG (one per page)'),
          ConvertTarget('png', 'PNG (one per page)'),
        ];
      case 'docx':
        return const [
          ConvertTarget(
            'pdf',
            'PDF',
            note: 'Formatted — pages, alignment, tables and figures kept',
          ),
          ConvertTarget('docx', 'Word (.docx) — copy'),
          ConvertTarget('txt', 'Text (.txt)'),
        ];
      case 'txt':
        return const [
          ConvertTarget('pdf', 'PDF'),
          ConvertTarget('docx', 'Word (.docx)'),
          ConvertTarget('txt', 'Text (.txt) — copy'),
        ];
      case 'md':
        return const [
          ConvertTarget('pdf', 'PDF'),
          ConvertTarget('docx', 'Word (.docx)'),
          ConvertTarget('txt', 'Text (.txt)'),
        ];
      case 'csv':
        return const [ConvertTarget('xlsx', 'Excel (.xlsx)')];
      case 'xlsx':
        return const [
          ConvertTarget('csv', 'CSV (one per sheet)'),
          ConvertTarget('pdf', 'PDF (table)'),
        ];
      case 'pptx':
        return const [
          ConvertTarget(
            'pdf',
            'PDF',
            note: 'Basic render — slide text and pictures',
          ),
        ];
      default:
        return const [];
    }
  }

  static String _stem(DocumentModel doc) {
    final dot = doc.name.lastIndexOf('.');
    return dot > 0 ? doc.name.substring(0, dot) : doc.name;
  }

  /// Runs the conversion and registers every produced file.
  /// Returns the created documents.
  static Future<List<DocumentModel>> convert(
    AppProvider app,
    DocumentModel doc,
    String target,
  ) async {
    final created = <DocumentModel>[];
    final stem = _stem(doc);
    final sourceBytes = await File(doc.path).readAsBytes();

    Future<DocumentModel> emit(String fileName, List<int> bytes) async {
      final path = await app.newOutputPath(fileName);
      await File(path).writeAsBytes(bytes);
      final createdDoc = await app.registerExistingFile(
        path,
        subjectId: doc.subjectId,
        docType: doc.docType,
      );
      created.add(createdDoc);
      return createdDoc;
    }

    switch ('${doc.extension}->$target') {
      case 'jpg->png':
      case 'jpeg->png':
      case 'webp->png':
        final decoded = img.decodeImage(sourceBytes)!;
        await emit('$stem.png', img.encodePng(decoded));
      case 'png->jpg':
      case 'webp->jpg':
        final decoded = img.decodeImage(sourceBytes)!;
        await emit('$stem.jpg', img.encodeJpg(decoded, quality: 92));
      case 'jpg->webp':
      case 'jpeg->webp':
      case 'png->webp':
        final webp = await FlutterImageCompress.compressWithList(
          sourceBytes,
          format: CompressFormat.webp,
          quality: 88,
        );
        await emit('$stem.webp', webp);
      case 'jpg->pdf':
      case 'jpeg->pdf':
      case 'png->pdf':
      case 'webp->pdf':
        created.add(
          await app.createPdfFromImages([
            // XFile from the existing library file.
            XFile(doc.path),
          ], subjectId: doc.subjectId),
        );
      case 'pdf->jpg':
      case 'pdf->png':
        final dir = await app.paperPilotDirPath();
        final pages = await PdfOpsService.renderPages(
          inputPath: doc.path,
          outputDir: '$dir/convert_${DateTime.now().millisecondsSinceEpoch}',
        );
        for (var i = 0; i < pages.length; i++) {
          final pageBytes = await File(pages[i]).readAsBytes();
          final out = target == 'png'
              ? pageBytes
              : img.encodeJpg(img.decodeImage(pageBytes)!, quality: 92);
          await emit('${stem}_page${i + 1}.$target', out);
        }
      case 'pdf->docx':
        final dir = await app.paperPilotDirPath();
        final pages = await PdfOpsService.renderPages(
          inputPath: doc.path,
          outputDir: '$dir/convert_${DateTime.now().millisecondsSinceEpoch}',
        );
        final texts = <String>[];
        for (final page in pages) {
          final outcome = await AiCamService.extractTextDetailed(page);
          texts.add(outcome.text);
        }
        await emit('$stem.docx', buildDocxFromText(texts.join('\n\n')));
      case 'docx->txt':
        await emit('$stem.txt', utf8.encode(docxToText(sourceBytes)));
      case 'docx->pdf':
        await emit(
          '$stem.pdf',
          await richDocToPdfBytes(parseDocxRich(sourceBytes)),
        );
      case 'docx->docx':
      case 'pdf->pdf':
      case 'txt->txt':
        await emit('${stem}_copy.$target', sourceBytes);
      case 'pdf->txt':
        final dir = await app.paperPilotDirPath();
        final pages = await PdfOpsService.renderPages(
          inputPath: doc.path,
          outputDir: '$dir/convert_${DateTime.now().millisecondsSinceEpoch}',
        );
        final texts = <String>[];
        for (var i = 0; i < pages.length; i++) {
          final outcome = await AiCamService.extractTextDetailed(pages[i]);
          if (outcome.text.trim().isNotEmpty) {
            texts.add(
              pages.length > 1
                  ? '— Page ${i + 1} —\n${outcome.text.trim()}'
                  : outcome.text.trim(),
            );
          }
        }
        await emit('$stem.txt', utf8.encode(texts.join('\n\n')));
      case 'md->txt':
        await emit('$stem.txt', utf8.encode(decodeTextFile(sourceBytes)));
      case 'txt->docx':
      case 'md->docx':
        await emit(
          '$stem.docx',
          buildDocxFromText(decodeTextFile(sourceBytes)),
        );
      case 'txt->pdf':
      case 'md->pdf':
        created.add(
          await app.createPdfFromText(
            title: stem,
            body: decodeTextFile(sourceBytes),
            subjectId: doc.subjectId,
            docType: doc.docType,
          ),
        );
      case 'csv->xlsx':
        await emit(
          '$stem.xlsx',
          buildXlsxFromRows(csvToRows(decodeTextFile(sourceBytes))),
        );
      case 'xlsx->csv':
        for (final sheet in xlsxSheets(sourceBytes)) {
          await emit(
            '${stem}_${sheet.name}.csv',
            utf8.encode(rowsToCsv(sheet.rows)),
          );
        }
      case 'xlsx->pdf':
        final pdf = pw.Document();
        for (final sheet in xlsxSheets(sourceBytes)) {
          pdf.addPage(
            pw.MultiPage(
              pageFormat: PdfPageFormat.a4.landscape,
              margin: const pw.EdgeInsets.all(28),
              build: (_) => [
                pw.Text(
                  sheet.name,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.TableHelper.fromTextArray(
                  data: sheet.rows,
                  headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9,
                  ),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                ),
              ],
            ),
          );
        }
        await emit('$stem.pdf', await pdf.save());
      case 'pptx->pdf':
        final pdf = pw.Document();
        for (final slide in pptxSlides(sourceBytes)) {
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4.landscape,
              margin: const pw.EdgeInsets.all(32),
              build: (_) => pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (slide.imageBytes != null)
                    pw.Image(
                      pw.MemoryImage(slide.imageBytes!),
                      height: 260,
                      fit: pw.BoxFit.contain,
                    ),
                  pw.SizedBox(height: 12),
                  pw.Text(slide.text, style: const pw.TextStyle(fontSize: 13)),
                ],
              ),
            ),
          );
        }
        await emit('$stem.pdf', await pdf.save());
      default:
        throw Exception(
          'PaperPilot cannot convert .${doc.extension} to .$target.',
        );
    }
    return created;
  }
}
