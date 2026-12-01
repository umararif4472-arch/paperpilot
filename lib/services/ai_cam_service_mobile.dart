import 'dart:io';

import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ScanOutcome {
  final List<String> imagePaths;
  final String? pdfPath;
  const ScanOutcome({this.imagePaths = const [], this.pdfPath});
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

  /// OCR one image. Returns '' on any failure — detection is a bonus,
  /// never a blocker for saving the document.
  static Future<String> extractText(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(imagePath),
      );
      return result.text;
    } catch (_) {
      return '';
    } finally {
      await recognizer.close();
    }
  }
}
