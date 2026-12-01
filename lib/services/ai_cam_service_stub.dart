/// Web / unsupported-platform stub: AI Cam and OCR need a phone.
class ScanOutcome {
  final List<String> imagePaths;
  final String? pdfPath;
  const ScanOutcome({this.imagePaths = const [], this.pdfPath});
}

class AiCamService {
  static bool get isSupported => false;

  static Future<ScanOutcome?> scanDocument() async => null;

  static Future<String> extractText(String imagePath) async => '';
}
