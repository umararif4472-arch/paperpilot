import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:edge_detection/edge_detection.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

class ScanOutcome {
  final List<String> imagePaths;
  final String? pdfPath;
  const ScanOutcome({this.imagePaths = const [], this.pdfPath});
}

class OcrOutcome {
  final String text;
  final String? error;

  /// Which engine produced the text: 'ML Kit' or 'Tesseract'.
  final String? engine;
  const OcrOutcome({this.text = '', this.error, this.engine});
  bool get hasText => text.trim().isNotEmpty;
}

/// AI Cam: Google ML Kit document scanner (edge detection, auto-crop,
/// filters — on-device and free) + ML Kit text recognition for OCR.
class AiCamService {
  static bool get isSupported => Platform.isAndroid || Platform.isIOS;

  static Future<ScanOutcome?> scanDocument() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: const {DocumentFormat.jpeg, DocumentFormat.pdf},
        pageLimit: 24,
        mode: ScannerMode.full,
        isGalleryImport: true,
      ),
    );
    try {
      final result = await scanner.scanDocument();
      final images = result.images ?? const <String>[];
      if (images.isEmpty && result.pdf == null) return null;
      String? pdfPath;
      final uri = result.pdf?.uri;
      if (uri != null) {
        final candidate = uri.startsWith('file://')
            ? Uri.parse(uri).toFilePath()
            : uri;
        if (await File(candidate).exists()) pdfPath = candidate;
      }
      return ScanOutcome(imagePaths: images, pdfPath: pdfPath);
    } finally {
      await scanner.close();
    }
  }

  /// OCR one image. Engine order: ML Kit first (with one retry —
  /// its Play-services model can still be warming up on first use);
  /// if ML Kit finds nothing or fails, Tesseract runs fully offline
  /// from data bundled inside the app, so Image → Text works on
  /// every phone. Real errors from both engines are reported.
  static Future<OcrOutcome> extractTextDetailed(String imagePath) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        final result = await recognizer.processImage(
          InputImage.fromFilePath(imagePath),
        );
        if (result.text.trim().isNotEmpty) {
          return OcrOutcome(text: result.text, engine: 'ML Kit');
        }
      } catch (e) {
        debugPrint('ML Kit OCR attempt failed: $e');
      } finally {
        // Closing must never mask the OCR result or its error.
        try {
          await recognizer.close();
        } catch (_) {}
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    }
    // Fallback: bundled Tesseract — no downloads, no Play services.
    try {
      final text = await FlutterTesseractOcr.extractText(
        imagePath,
        language: 'eng',
        args: {'preserve_interword_spaces': '1'},
      );
      if (text.trim().isNotEmpty) {
        return OcrOutcome(text: text, engine: 'Tesseract');
      }
    } catch (e) {
      debugPrint('Tesseract OCR failed: $e');
      return const OcrOutcome(
        error:
            'Both text engines found no readable text in this image. '
            'Try a clearer, well-lit photo.',
      );
    }
    return const OcrOutcome(
      error:
          'No readable text found by either engine (ML Kit + the '
          'built-in offline reader). Try a clearer, well-lit photo '
          'of printed text.',
    );
  }

  /// Built-in scanner that does NOT depend on Google Play services:
  /// live camera with edge detection + crop + B&W filter (or gallery
  /// import with crop). Saves the page to a temp file and returns
  /// its path, or null if the user cancelled.
  static Future<String?> scanPageWithEdgeDetection({
    bool fromGallery = false,
  }) async {
    final dir = await getTemporaryDirectory();
    final saveTo =
        '${dir.path}/scan_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ok = fromGallery
        ? await EdgeDetection.detectEdgeFromGallery(saveTo)
        : await EdgeDetection.detectEdge(
            saveTo,
            canUseGallery: true,
            androidScanTitle: 'Scan document',
            androidCropTitle: 'Crop page',
            androidCropBlackWhiteTitle: 'B&W',
            androidCropReset: 'Reset',
          );
    if (!ok) return null;
    return await File(saveTo).exists() ? saveTo : null;
  }

  static Future<String> extractText(String imagePath) async =>
      (await extractTextDetailed(imagePath)).text;
}
