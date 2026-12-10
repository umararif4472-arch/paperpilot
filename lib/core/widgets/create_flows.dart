import '../human_error.dart';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../data/models/document_model.dart';
import '../../features/ocr/ocr_result_screen.dart';
import '../../providers/app_provider.dart';
import '../../services/ai_cam_service.dart';
import '../../services/pdf_ops_service.dart';
import 'subject_widgets.dart';

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Images -> PDF flow with OCR-based subject detection.
Future<void> createPdfFromGallery(BuildContext context) async {
  final picker = ImagePicker();
  final images = await picker.pickMultiImage(imageQuality: 92, maxWidth: 2400);
  if (images.isEmpty || !context.mounted) return;
  await _fileImagesAsPdf(context, images.map((e) => e.path).toList());
}

Future<void> _fileImagesAsPdf(
  BuildContext context,
  List<String> imagePaths,
) async {
  final app = context.read<AppProvider>();
  var ocrText = '';
  if (AiCamService.isSupported && imagePaths.isNotEmpty) {
    ocrText = await AiCamService.extractText(imagePaths.first);
  }
  if (!context.mounted) return;
  final suggestion = app.suggestSubject(ocrText);
  final pick = await showSubjectPicker(
    context,
    currentSubjectId: suggestion?.subject.id,
    suggestedId: suggestion?.subject.id,
    suggestedConfidence: suggestion?.confidence,
  );
  if (pick == null || !context.mounted) return;
  try {
    final doc = await app.createPdfFromImages(
      imagePaths.map((p) => XFile(p)).toList(),
      subjectId: pick.subjectId,
      ocrText: ocrText.isEmpty ? null : ocrText,
    );
    if (context.mounted) _snack(context, '${doc.name} created successfully!');
  } catch (e) {
    if (context.mounted) {
      _snack(context, humanError(e, fallback: 'Could not create the PDF.'));
    }
  }
}

/// AI Cam flow: ML Kit document scanner (edge detect, auto-crop,
/// filters) -> OCR -> AI subject suggestion -> saved PDF.
/// If the Google scanner cannot run on this phone, fall back to a
/// camera/gallery flow that always works.
Future<void> scanWithAiCam(BuildContext context) async {
  if (!AiCamService.isSupported) {
    _snack(context, 'AI Cam works on your phone — open PaperPilot there.');
    return;
  }
  ScanOutcome? outcome;
  Object? scanError;
  try {
    outcome = await AiCamService.scanDocument();
  } catch (e) {
    scanError = e;
  }
  if (!context.mounted) return;

  if (outcome == null) {
    if (scanError != null) {
      final useFallback = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Scanner needs a hand'),
          content: Text(
            'The Google document scanner could not run on this phone '
            '($scanError). This usually means its Play Services module '
            'is still downloading or needs an update.\n\n'
            'No problem — PaperPilot has a built-in scanner that '
            'needs no Google services: live edge detection, crop and '
            'filters, then the same OCR and subject filing.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Use built-in scanner'),
            ),
          ],
        ),
      );
      if (useFallback == true && context.mounted) {
        await scanWithBuiltInScanner(context);
      }
    }
    return;
  }

  final app = context.read<AppProvider>();
  var ocrText = '';
  if (outcome.imagePaths.isNotEmpty) {
    ocrText = await AiCamService.extractText(outcome.imagePaths.first);
  }
  if (!context.mounted) return;
  final suggestion = app.suggestSubject(ocrText);
  final pick = await showSubjectPicker(
    context,
    currentSubjectId: suggestion?.subject.id,
    suggestedId: suggestion?.subject.id,
    suggestedConfidence: suggestion?.confidence,
  );
  if (pick == null || !context.mounted) return;
  try {
    final doc = await app.registerScanned(
      pdfPath: outcome.pdfPath,
      imagePaths: outcome.imagePaths,
      subjectId: pick.subjectId,
      ocrText: ocrText.isEmpty ? null : ocrText,
    );
    if (context.mounted) _snack(context, 'Scan saved: ${doc.name}');
  } catch (e) {
    if (context.mounted) {
      _snack(context, humanError(e, fallback: 'Could not save the scan.'));
    }
  }
}

/// Image -> Text (OCR): choose camera or gallery, recognise, then
/// show the result screen (copy / note / PDF / Word).
Future<void> extractTextFromImage(BuildContext context) async {
  if (!AiCamService.isSupported) {
    _snack(context, 'Text recognition works on your phone.');
    return;
  }
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(sheet, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Pick from gallery'),
            onTap: () => Navigator.pop(sheet, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return;
  final picker = ImagePicker();
  final image = await picker.pickImage(
    source: source,
    imageQuality: 92,
    maxWidth: 2400,
  );
  if (image == null || !context.mounted) return;

  _snack(context, 'Reading text…');
  final outcome = await AiCamService.extractTextDetailed(image.path);
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => OcrResultScreen(
        text: outcome.text,
        error: outcome.error,
        engine: outcome.engine,
      ),
    ),
  );
}

/// Extract text from a library document — a picture, or every
/// page of a PDF — on-device (ML Kit first, Tesseract fallback),
/// then the result screen with Copy / Share / Save as .txt.
Future<void> extractTextFromDocument(
  BuildContext context,
  DocumentModel document,
) async {
  if (!AiCamService.isSupported) {
    _snack(context, 'Text recognition works on your phone.');
    return;
  }
  _snack(context, 'Reading text…');
  try {
    final buffer = StringBuffer();
    String? engine;
    if (document.extension == 'pdf') {
      final app = context.read<AppProvider>();
      final dir = await app.paperPilotDirPath();
      final pages = await PdfOpsService.renderPages(
        inputPath: document.path,
        outputDir: '$dir/ocr_${DateTime.now().millisecondsSinceEpoch}',
      );
      for (var i = 0; i < pages.length; i++) {
        final outcome = await AiCamService.extractTextDetailed(pages[i]);
        engine ??= outcome.engine;
        if (outcome.text.trim().isNotEmpty) {
          if (pages.length > 1) buffer.writeln('— Page ${i + 1} —');
          buffer.writeln(outcome.text.trim());
          buffer.writeln();
        }
      }
    } else {
      final outcome = await AiCamService.extractTextDetailed(document.path);
      engine = outcome.engine;
      buffer.write(outcome.text.trim());
    }
    if (!context.mounted) return;
    final text = buffer.toString().trim();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OcrResultScreen(
          text: text,
          error: text.isEmpty
              ? 'No readable text found in this '
                    '${document.extension == 'pdf' ? 'PDF' : 'picture'}. '
                    'Try a clearer, well-lit image of printed text.'
              : null,
          engine: engine,
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      _snack(
        context,
        humanError(e, fallback: 'Could not extract text from this file.'),
      );
    }
  }
}

/// Built-in scanner flow (no Google Play services): edge-detection
/// camera (or gallery crop) page by page, then the normal
/// OCR + AI subject filing into a PDF.
Future<void> scanWithBuiltInScanner(BuildContext context) async {
  if (!AiCamService.isSupported) {
    _snack(context, 'Scanning works on your phone — open PaperPilot there.');
    return;
  }
  final pages = <String>[];
  while (context.mounted) {
    final fromGallery = pages.isEmpty
        ? await showModalBottomSheet<bool>(
            // Loop condition is the mounted guard for this context.
            // ignore: use_build_context_synchronously
            context: context,
            builder: (sheet) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: const Text('Scan with camera'),
                    subtitle: const Text('Edge detection + crop, built in'),
                    onTap: () => Navigator.pop(sheet, false),
                  ),
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('Pick from gallery'),
                    subtitle: const Text('Crop a photo you already have'),
                    onTap: () => Navigator.pop(sheet, true),
                  ),
                ],
              ),
            ),
          )
        : false;
    if (fromGallery == null || !context.mounted) break;
    String? path;
    try {
      path = await AiCamService.scanPageWithEdgeDetection(
        fromGallery: fromGallery,
      );
    } catch (e) {
      if (context.mounted) {
        _snack(
          context,
          humanError(e, fallback: 'The built-in scanner could not open.'),
        );
      }
      break;
    }
    if (path == null) break;
    pages.add(path);
    if (!context.mounted) break;
    final addMore = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Page ${pages.length} scanned'),
        content: const Text('Add another page, or finish and file it?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Finish'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Add page'),
          ),
        ],
      ),
    );
    if (addMore != true) break;
  }
  if (pages.isEmpty || !context.mounted) return;
  await _fileImagesAsPdf(context, pages);
}
