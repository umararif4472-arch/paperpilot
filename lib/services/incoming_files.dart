// The contexts below are re-fetched from the root navigator key
// after every await, which is the safe pattern for intent handling.
// ignore_for_file: use_build_context_synchronously
import '../core/human_error.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/models/document_model.dart';
import '../features/viewer/file_viewer_screens.dart';
import '../providers/app_provider.dart';

/// Handles files that arrive from outside the app — "Open with"
/// (ACTION_VIEW) and the share sheet (ACTION_SEND /
/// SEND_MULTIPLE), both on cold start and while running.
///
/// The native side (MainActivity) copies each shared file into
/// the app cache and hands Dart plain file paths. Each file then
/// goes through the SAME import path as "Add document", and the
/// first one opens straight in its viewer. Types PaperPilot
/// cannot read get the honest unsupported message — never a crash.
class IncomingFiles {
  static final navigatorKey = GlobalKey<NavigatorState>();

  static const _method = MethodChannel('paperpilot/incoming');
  static const _stream = EventChannel('paperpilot/incoming_stream');

  static StreamSubscription<dynamic>? _subscription;
  static bool _handling = false;

  /// Call once from the root widget: cold-start intent + stream.
  static void start() {
    _method
        .invokeMethod<List<dynamic>>('getInitialFiles')
        .then((files) {
          if (files != null && files.isNotEmpty) handle(_toFiles(files));
        })
        .catchError((_) {});
    _subscription ??= _stream.receiveBroadcastStream().listen((event) {
      if (event is List && event.isNotEmpty) handle(_toFiles(event));
    }, onError: (_) {});
  }

  static List<File> _toFiles(List<dynamic> raw) {
    return [
      for (final entry in raw)
        if (entry is Map && entry['path'] is String)
          File(entry['path'] as String),
    ];
  }

  static Future<void> handle(List<File> files) async {
    if (_handling) return;
    _handling = true;
    try {
      // Wait until the navigator is actually on screen.
      var tries = 0;
      while (navigatorKey.currentContext == null && tries < 50) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        tries++;
      }
      final context = navigatorKey.currentContext;
      if (context == null) return;
      final app = context.read<AppProvider>();
      await app.ready;
      if (navigatorKey.currentContext == null) return;

      DocumentModel? firstImported;
      var importedCount = 0;
      String? lastError;
      for (final file in files) {
        try {
          final doc = await app.importPdfFile(file);
          importedCount++;
          firstImported ??= doc;
        } catch (e) {
          lastError = humanError(
            e,
            fallback: 'PaperPilot can\'t open that file.',
          );
        }
      }

      final navContext = navigatorKey.currentContext;
      if (navContext == null) return;
      if (firstImported != null) {
        if (importedCount > 1) {
          ScaffoldMessenger.of(navContext).showSnackBar(
            SnackBar(
              content: Text('$importedCount files added to your library.'),
            ),
          );
        }
        await openDocumentViewer(navContext, firstImported);
      } else if (lastError != null) {
        ScaffoldMessenger.of(navContext)
            .showSnackBar(SnackBar(content: Text(lastError)));
      }
    } catch (e) {
      final navContext = navigatorKey.currentContext;
      if (navContext != null) {
        ScaffoldMessenger.of(navContext).showSnackBar(
          SnackBar(
            content: Text(humanError(e, fallback: 'Could not open that file.')),
          ),
        );
      }
    } finally {
      _handling = false;
    }
  }
}
