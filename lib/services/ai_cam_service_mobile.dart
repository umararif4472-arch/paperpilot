import 'dart:io';

import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ScanOutcome {
  final List<String> imagePaths;
  final String? pdfPath;
  const ScanOutcome({this.imagePaths = const [], this.pdfPath});
}

class OcrOutcome {
  final String text;
  final String? error;
  const OcrOutcome({this.text = '', this.error});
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

  /// OCR one image with full error reporting and one automatic retry.
  /// The ML Kit model is delivered by Google Play services and can
  /// still be warming up on first use — the retry covers that, and a
  /// real failure is reported instead of silently returning nothing.
  static Future<OcrOutcome> extractTextDetailed(String imagePath) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        final result = await recognizer.processImage(
          InputImage.fromFilePath(imagePath),
        );
        if (result.text.trim().isNotEmpty || attempt == 1) {
          return OcrOutcome(text: result.text);
        }
      } catch (e) {
        lastError = e;
      } finally {
        await recognizer.close();
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    }
    return OcrOutcome(
      error:
          'Text recognition failed on this device'
          '${lastError == null ? '' : ': $lastError'}. '
          'Check that Google Play services is updated, then try again.',
    );
  }

  static Future<String> extractText(String imagePath) async =>
      (await extractTextDetailed(imagePath)).text;
}
