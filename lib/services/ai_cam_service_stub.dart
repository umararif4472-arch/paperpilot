/// Web / unsupported-platform stub: AI Cam and OCR need a phone.
class ScanOutcome {
  final List<String> imagePaths;
  final String? pdfPath;
  const ScanOutcome({this.imagePaths = const [], this.pdfPath});
}

class OcrOutcome {
  final String text;
  final String? error;
  final String? engine;
  const OcrOutcome({this.text = '', this.error, this.engine});
  bool get hasText => text.trim().isNotEmpty;
}

class AiCamService {
  static bool get isSupported => false;

  static Future<ScanOutcome?> scanDocument() async => null;

  static Future<OcrOutcome> extractTextDetailed(String imagePath) async =>
      const OcrOutcome(error: 'Text recognition works on your phone.');

  static Future<String> extractText(String imagePath) async => '';

  static Future<String?> scanPageWithEdgeDetection({
    bool fromGallery = false,
  }) async => null;
}
