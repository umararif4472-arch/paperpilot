import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/core/widgets/animated_import_button.dart';

void main() {
  testWidgets('import button walks Idle → Picked → Importing → Done', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedImportButton(
            onPick: () async => (path: '/tmp/notes.pdf', name: 'notes.pdf'),
            onImport: (path, onProgress) async {
              onProgress(0.5);
              await Future<void>.delayed(const Duration(milliseconds: 700));
              onProgress(1.0);
              await Future<void>.delayed(const Duration(milliseconds: 100));
              onProgress(null); // organizing
              await Future<void>.delayed(const Duration(milliseconds: 700));
            },
          ),
        ),
      ),
    );

    // Idle
    expect(find.text('Add document'), findsOneWidget);

    await tester.tap(find.text('Add document'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Picked: the file name shows
    expect(find.text('notes.pdf'), findsOneWidget);

    // Importing: percentage from the real progress callback
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.textContaining('50%'), findsOneWidget);

    // Organizing (indeterminate) phase
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();
    expect(find.text('Organizing…'), findsOneWidget);

    // Done holds ~1.2s then returns to Idle
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(find.text('Added'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump();
    expect(find.text('Add document'), findsOneWidget);
  });

  testWidgets('import failure shows the error state, then recovers', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedImportButton(
            onPick: () async => (path: '/tmp/bad.pdf', name: 'bad.pdf'),
            onImport: (path, onProgress) async =>
                throw Exception('That file could not be read.'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Add document'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('could not be read'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('Add document'), findsOneWidget);
  });
}
