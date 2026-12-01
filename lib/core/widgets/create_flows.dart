import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../providers/app_provider.dart';
import '../../services/ai_cam_service.dart';
import 'subject_widgets.dart';

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Images -> PDF flow with OCR-based subject detection.
Future<void> createPdfFromGallery(BuildContext context) async {
  final picker = ImagePicker();
  final images = await picker.pickMultiImage(imageQuality: 90);
  if (images.isEmpty || !context.mounted) return;

  final app = context.read<AppProvider>();
  var ocrText = '';
  if (AiCamService.isSupported) {
    ocrText = await AiCamService.extractText(images.first.path);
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
      images,
      subjectId: pick.subjectId,
      ocrText: ocrText.isEmpty ? null : ocrText,
    );
    if (context.mounted) _snack(context, '${doc.name} created successfully!');
  } catch (e) {
    if (context.mounted) _snack(context, 'Could not create PDF: $e');
  }
}

/// AI Cam flow: ML Kit document scanner (edge detect, auto-crop,
/// filters) -> OCR -> AI subject suggestion -> saved PDF.
Future<void> scanWithAiCam(BuildContext context) async {
  if (!AiCamService.isSupported) {
    _snack(context, 'AI Cam works on your phone — open PaperPilot there.');
    return;
  }
  final ScanOutcome? outcome;
  try {
    outcome = await AiCamService.scanDocument();
  } catch (e) {
    if (context.mounted) _snack(context, 'Scanner could not start: $e');
    return;
  }
  if (outcome == null || !context.mounted) return;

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
    if (context.mounted) _snack(context, 'Could not save scan: $e');
  }
}

/// Image -> Text (OCR) flow: shows the recognised text so it can be
/// copied or turned into a note.
Future<void> extractTextFromImage(BuildContext context) async {
  if (!AiCamService.isSupported) {
    _snack(context, 'Text recognition works on your phone.');
    return;
  }
  final picker = ImagePicker();
  final image = await picker.pickImage(
    source: ImageSource.gallery,
    imageQuality: 90,
  );
  if (image == null || !context.mounted) return;
  final text = await AiCamService.extractText(image.path);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Recognised text'),
      content: SingleChildScrollView(
        child: SelectableText(
          text.isEmpty ? 'No text was found in this image.' : text,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
