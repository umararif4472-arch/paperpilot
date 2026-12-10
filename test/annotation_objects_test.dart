import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/features/editor/annotation_objects.dart';

/// v1.8.0 — movable/editable annotation objects: move clamping,
/// resize clamping, and object state the bake renders from.
void main() {
  group('annotation objects', () {
    test('text object moves by fraction delta and stays on page', () {
      final object = TextObject(const Offset(0.2, 0.3), 'Umar Arif');
      object.at = movedFraction(object.at, const Offset(0.25, 0.1));
      expect(object.at, const Offset(0.45, 0.4));

      // Dragging far past the edge clamps instead of losing it.
      object.at = movedFraction(object.at, const Offset(5, -5));
      expect(object.at.dx, 0.97);
      expect(object.at.dy, 0.0);
    });

    test('text object edits in place and resizes within limits', () {
      final object = TextObject(const Offset(0.1, 0.1), 'Draft');
      object.text = 'Final answer';
      expect(object.text, 'Final answer');

      object.sizeScale = clampedTextScale(object.sizeScale + 0.15);
      expect(object.sizeScale, closeTo(1.15, 0.001));
      expect(clampedTextScale(99), 3.0);
      expect(clampedTextScale(0.01), 0.5);
    });

    test('signature object moves and resizes within limits', () {
      final object = SignObject(
        const Offset(0.5, 0.8),
        Uint8List.fromList([1, 2, 3]),
      );
      expect(object.widthFraction, 0.35);
      object.widthFraction = clampedSignWidth(object.widthFraction + 0.2);
      expect(object.widthFraction, closeTo(0.55, 0.001));
      expect(clampedSignWidth(2), 0.95);
      expect(clampedSignWidth(0.001), 0.08);

      object.at = movedFraction(object.at, const Offset(-0.2, -0.3));
      expect(object.at, const Offset(0.3, 0.5));
    });
  });
}
