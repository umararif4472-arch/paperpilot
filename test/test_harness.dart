import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:flutter_image_compress_common/flutter_image_compress_common.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Shared harness for the v1.7.0 hardening sweep: a real temp
/// documents directory, in-memory preferences, and mocked native
/// channels for the PDF renderer and the image compressor, so the
/// app's real services run end to end on the test machine.
class TestHarness {
  static Directory? _root;

  static Directory get root => _root!;

  static Future<void> setUp() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Native plugins gate some features by platform (e.g. WebP
    // encode is Android/iOS only) — the app only ships on Android.
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    _root = await Directory.systemTemp.createTemp('paperpilot_test_');

    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();

    // Route the image compressor to its method-channel impl so the
    // channel mock below answers (the default test platform is an
    // "unsupported" stub).
    FlutterImageCompressCommon.registerWith();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    // path_provider → temp documents dir
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return _root!.path;
        }
        return _root!.path;
      },
    );

    // pdf_combiner renderer: writes a real tiny PNG per page into
    // the (already created) output dir, like the native side does.
    messenger.setMockMethodCallHandler(const MethodChannel('pdf_combiner'), (
      call,
    ) async {
      if (call.method == 'createImageFromPDF') {
        final args = call.arguments as Map<dynamic, dynamic>;
        final dir = args['outputDirPath'] as String;
        final image = img.Image(width: 24, height: 32);
        img.fill(image, color: img.ColorRgb8(240, 240, 240));
        final png = img.encodePng(image);
        final out = File('$dir/image_1.png');
        await out.writeAsBytes(png);
        return <String>[out.path];
      }
      if (call.method == 'mergeMultiplePDF') {
        final args = call.arguments as Map<dynamic, dynamic>;
        final out = args['outputDirPath'] as String;
        await File(out).writeAsBytes('%PDF-1.4 merged'.codeUnits);
        return out;
      }
      return null;
    });

    // flutter_image_compress: echo a real WebP-ish payload — in
    // tests we return valid PNG bytes; the point is exercising the
    // Dart pipeline, not the native codec.
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_image_compress'),
      (call) async {
        if (call.method == 'compressWithList') {
          final args = call.arguments as List<dynamic>;
          return args.first as Uint8List;
        }
        if (call.method == 'compressWithFile') {
          final args = call.arguments as Map<dynamic, dynamic>;
          return File(args['path'] as String).readAsBytes();
        }
        return null;
      },
    );
  }

  static Future<void> tearDown() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('pdf_combiner'),
      null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_image_compress'),
      null,
    );
    if (_root != null && await _root!.exists()) {
      await _root!.delete(recursive: true);
    }
  }
}
