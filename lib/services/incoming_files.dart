// The contexts below are re-fetched from the root navigator key
// after every await, which is the safe pattern for intent handling.
// ignore_for_file: use_build_context_synchronously
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../data/models/document_model.dart';
import '../features/viewer/file_viewer_screens.dart';
import '../providers/app_provider.dart';

/// Handles files that arrive from outside the app — "Open with"
/// (ACTION_VIEW) and the share sheet (ACTION_SEND /
/// SEND_MULTIPLE), both on cold start and while running.
///
/// Each file goes through the SAME import path as "Add document"
/// (copied into the library), then the first one opens straight
/// in its viewer. Types PaperPilot cannot read get the honest
/// unsupported message — never a crash.
class IncomingFiles {
  static final navigatorKey = GlobalKey<NavigatorState>();

  static StreamSubscription<List<SharedMediaFile>>? _subscription;
  static bool _handling = false;

  /// Call once from the root widget: cold-start intent + stream.
  static void start() {
    ReceiveSharingIntent.instance
        .getInitialMedia()
        .then((files) {
          if (files.isNotEmpty) handle(files);
          ReceiveSharingIntent.instance.reset();
        })
        .catchError((_) {});
    _subscription ??= ReceiveSharingIntent.instance.getMediaStream().listen((
      files,
    ) {
      if (files.isNotEmpty) handle(files);
      ReceiveSharingIntent.instance.reset();
    }, onError: (_) {});
  }

  static Future<void> handle(List<SharedMediaFile> files) async {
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
      for (final shared in files) {
        if (shared.type == SharedMediaType.text ||
            shared.type == SharedMediaType.url) {
          lastError = 'PaperPilot opens files, not shared text or links.';
          continue;
        }
        try {
          final doc = await app.importPdfFile(File(shared.path));
          importedCount++;
          firstImported ??= doc;
        } catch (e) {
          lastError = e.toString().replaceFirst('Exception: ', '');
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
        ScaffoldMessenger.of(
          navContext,
        ).showSnackBar(SnackBar(content: Text('Could not open that file: $e')));
      }
    } finally {
      _handling = false;
    }
  }
}
