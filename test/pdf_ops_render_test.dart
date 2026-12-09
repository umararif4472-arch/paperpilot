import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/services/pdf_ops_service.dart';

/// Regression test for the v1.6.1 viewer crash:
/// PlatformException(IMAGE_CREATION_ERROR, .../view_TS/image_1.png:
/// ENOENT) — pdf_combiner writes page images into the output
/// directory without creating it. renderPages must create the
/// directory BEFORE invoking the plugin.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renderPages creates the output directory first', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('pdf_combiner'), (
      call,
    ) async {
      if (call.method == 'createImageFromPDF') {
        final args = call.arguments as Map<dynamic, dynamic>;
        final dir = args['outputDirPath'] as String;
        // The plugin would fail here in production if missing.
        expect(
          Directory(dir).existsSync(),
          isTrue,
          reason: 'output dir must exist before the plugin writes',
        );
        return <String>['$dir/image_1.png'];
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        const MethodChannel('pdf_combiner'),
        null,
      ),
    );

    final temp = await Directory.systemTemp.createTemp('pp_render_');
    addTearDown(() => temp.delete(recursive: true));
    final nested = '${temp.path}/view_123/sub';

    final fakePdf = File('${temp.path}/fake.pdf');
    await fakePdf.writeAsBytes('%PDF-1.4\n%%EOF'.codeUnits);
    final pages = await PdfOpsService.renderPages(
      inputPath: fakePdf.path,
      outputDir: nested,
    );
    expect(pages, ['$nested/image_1.png']);
    expect(Directory(nested).existsSync(), isTrue);
  });
}
