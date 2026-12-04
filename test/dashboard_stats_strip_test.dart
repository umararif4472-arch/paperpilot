import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/core/widgets/dashboard_stats_strip.dart';

void main() {
  testWidgets('stats strip shows real counts and formatted storage', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DashboardStatsStrip(
            documents: 12,
            subjects: 3,
            storageBytes: 5767168, // 5.5 MB
          ),
        ),
      ),
    );
    // Let the count-up tweens finish.
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump();

    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Subjects'), findsOneWidget);
    expect(find.text('Storage'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('5.5 MB'), findsOneWidget);
  });

  test('formatBytes formats honestly', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(2048), '2.0 KB');
    expect(formatBytes(5767168), '5.5 MB');
    expect(formatBytes(0), '0 B');
  });
}
