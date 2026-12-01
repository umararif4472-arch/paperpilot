import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/app.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:provider/provider.dart';

Widget app() => ChangeNotifierProvider(
  create: (_) => AppProvider(),
  child: const PaperPilotApp(),
);

void main() {
  testWidgets('Home shows AI Cam and all five tabs', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('Your documents,\nunder control.'), findsOneWidget);
    expect(find.text('Scan Document'), findsOneWidget);
    expect(find.text('Images to PDF'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Notes'), findsWidgets);
    expect(find.text('Files'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('Notes tab opens the organizer', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.tap(find.text('Notes').last);
    await tester.pump();
    expect(find.text('Notes Organizer'), findsOneWidget);
    expect(find.text('New note'), findsOneWidget);
  });

  testWidgets('Tools tab shows working tools', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.tap(find.text('Tools'));
    await tester.pump();
    expect(find.text('Tools'), findsWidgets);
    expect(find.text('Scan Document'), findsOneWidget);
    await tester.drag(find.byType(GridView), const Offset(0, -300));
    await tester.pump();
    expect(find.text('Text to Word'), findsOneWidget);
  });
}
