import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pdf_combiner/models/image_from_pdf_config.dart';
import 'package:pdf_combiner/models/merge_input.dart';
import 'package:pdf_combiner/pdf_combiner.dart';

/// Real PDF operations.
/// Merge + page rendering use pdf_combiner (native). Split, reorder
/// and compress use PaperPilot's own Android channel (PdfRenderer /
/// PdfDocument) — all fully offline.
class PdfOpsService {
  static const MethodChannel _channel = MethodChannel('paperpilot/pdf_ops');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<int> pageCount(String path) async {
    final count = await _channel.invokeMethod<int>('pageCount', {'path': path});
    return count ?? 0;
  }

  static Future<String> merge({
    required List<String> inputPaths,
    required String outputPath,
  }) {
    return PdfCombiner.mergeMultiplePDFs(
      inputs: inputPaths.map(MergeInput.path).toList(),
      outputPath: outputPath,
    );
  }

  /// Renders every page of a PDF to images (viewer, markup,
  /// converter). The output directory is created FIRST —
  /// pdf_combiner writes image_1.png… into it without creating it,
  /// which crashed the viewer with ENOENT (v1.6.1 bug).
  static Future<List<String>> renderPages({
    required String inputPath,
    required String outputDir,
  }) async {
    await Directory(outputDir).create(recursive: true);
    return PdfCombiner.createImageFromPDF(
      input: MergeInput.path(inputPath),
      outputDirPath: outputDir,
      config: const ImageFromPdfConfig(createOneImage: false),
    );
  }

  static Future<List<String>> split({
    required String path,
    required String outDir,
    required String prefix,
  }) async {
    final result = await _channel.invokeMethod<List<dynamic>>('splitPdf', {
      'path': path,
      'outDir': outDir,
      'prefix': prefix,
    });
    return (result ?? []).cast<String>();
  }

  static Future<void> reorder({
    required String path,
    required String outputPath,
    required List<int> order,
  }) async {
    await _channel.invokeMethod<void>('reorderPdf', {
      'path': path,
      'outPath': outputPath,
      'order': order,
    });
  }

  /// scale: 1.4 = light, 1.0 = medium, 0.7 = strong compression.
  static Future<void> compress({
    required String path,
    required String outputPath,
    required double scale,
  }) async {
    await _channel.invokeMethod<void>('compressPdf', {
      'path': path,
      'outPath': outputPath,
      'scale': scale,
    });
  }
}
