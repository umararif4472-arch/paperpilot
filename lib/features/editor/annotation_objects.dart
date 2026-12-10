import 'dart:typed_data';
import 'dart:ui';

/// Movable annotation objects on a PDF page (v1.8.0).
///
/// Positions are fractions of the page size (0..1), so what the
/// user sees on screen is exactly where the bake renders it at
/// full resolution. Text and signature objects can be selected,
/// dragged, edited (text), resized and deleted before saving —
/// they are no longer one-shot stamps.
class TextObject {
  Offset at;
  String text;

  /// Multiplier over the base font size (1.0 = default).
  double sizeScale;

  TextObject(this.at, this.text, {this.sizeScale = 1.0});
}

class SignObject {
  Offset at;
  Uint8List png;

  /// Width as a fraction of the page width.
  double widthFraction;

  SignObject(this.at, this.png, {this.widthFraction = 0.35});
}

/// Move an object by a fraction delta, keeping it on the page.
Offset movedFraction(Offset at, Offset deltaFraction) {
  return Offset(
    (at.dx + deltaFraction.dx).clamp(0.0, 0.97),
    (at.dy + deltaFraction.dy).clamp(0.0, 0.97),
  );
}

/// Clamp a signature width fraction to a sane range.
double clampedSignWidth(double widthFraction) =>
    widthFraction.clamp(0.08, 0.95);

/// Clamp a text size multiplier to a sane range.
double clampedTextScale(double sizeScale) => sizeScale.clamp(0.5, 3.0);
