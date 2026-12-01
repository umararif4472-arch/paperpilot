import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/app.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('PaperPilot shows home and bottom navigation', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: const PaperPilotApp(),
      ),
    );
    await tester.pump();
    expect(find.text('PaperPilot'), findsWidgets);
    expect(find.text('Images to PDF'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('Tools tab shows Auto-Organize as coming soon', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: const PaperPilotApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Tools'));
    await tester.pump();
    expect(find.text('PDF Tools'), findsOneWidget);
    await tester.drag(find.byType(GridView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Auto-Organize Notes'), findsOneWidget);
  });
}
