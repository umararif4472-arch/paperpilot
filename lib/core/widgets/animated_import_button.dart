import '../human_error.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Progress callback for imports: a value in [0, 1] while bytes are
/// being copied, or null for an indeterminate phase (organizing).
typedef ImportProgress = void Function(double? progress);

enum _ImportState { idle, picked, importing, organizing, done, error }

/// Animated document import button, inspired by the "Upload Button
/// V2" component Umar shared — rebuilt in the PaperPilot brand
/// (Obsidian & Gold, Editorial Paper):
///
/// idle (pill, "Add document") → picked (file name) → importing
/// (gold fill sweeps with a REAL byte-progress percentage) →
/// organizing (indeterminate) → done (checkmark + "Added", holds
/// ~1.2s) → idle. Failures flash a muted red with the error and a
/// small shake — never silent.
class AnimatedImportButton extends StatefulWidget {
  /// Opens the file picker; returns the picked file path + display
  /// name, or null when the user cancels.
  final Future<({String path, String name})?> Function() onPick;

  /// Imports the picked file, reporting genuine progress.
  final Future<void> Function(String path, ImportProgress onProgress) onImport;

  const AnimatedImportButton({
    super.key,
    required this.onPick,
    required this.onImport,
  });

  @override
  State<AnimatedImportButton> createState() => _AnimatedImportButtonState();
}

class _AnimatedImportButtonState extends State<AnimatedImportButton>
    with SingleTickerProviderStateMixin {
  _ImportState _state = _ImportState.idle;
  double _progress = 0;
  String? _fileName;
  String? _error;
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  bool get _busy =>
      _state == _ImportState.picked ||
      _state == _ImportState.importing ||
      _state == _ImportState.organizing;

  Future<void> _start() async {
    if (_busy || _state == _ImportState.done) return;
    try {
      final picked = await widget.onPick();
      if (picked == null || !mounted) return;
      setState(() {
        _state = _ImportState.picked;
        _fileName = picked.name;
        _error = null;
      });
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted) return;
      setState(() {
        _state = _ImportState.importing;
        _progress = 0;
      });
      await widget.onImport(picked.path, (progress) {
        if (!mounted) return;
        setState(() {
          if (progress == null) {
            _state = _ImportState.organizing;
          } else {
            _state = _ImportState.importing;
            _progress = progress.clamp(0, 1).toDouble();
          }
        });
      });
      if (!mounted) return;
      setState(() => _state = _ImportState.done);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted) return;
      setState(() {
        _state = _ImportState.idle;
        _fileName = null;
        _progress = 0;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _state = _ImportState.error;
        _error = humanError(e, fallback: 'Could not add that file.');
      });
      _shake.forward(from: 0);
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      setState(() {
        _state = _ImportState.idle;
        _fileName = null;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = _state == _ImportState.error
        ? const Color(0xFF8E3B34)
        : (dark ? AppTheme.darkSurface : AppTheme.obsidian);
    final fillFraction = switch (_state) {
      _ImportState.importing => _progress,
      _ImportState.organizing || _ImportState.done => 1.0,
      _ => 0.0,
    };

    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final dx = _shake.isAnimating
            ? math.sin(_shake.value * math.pi * 5) * 7 * (1 - _shake.value)
            : 0.0;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _busy ? null : _start,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeInOutCubic,
            height: 54,
            decoration: BoxDecoration(
              color: baseColor,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _state == _ImportState.error
                    ? const Color(0xFF8E3B34)
                    : AppTheme.gold.withValues(alpha: 0.45),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Stack(
                children: [
                  // Gold progress fill sweeping across the pill.
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                        widthFactor: fillFraction,
                        heightFactor: 1,
                        child: Container(color: AppTheme.gold),
                      ),
                    ),
                  ),
                  Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: _content(dark),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(bool dark) {
    final onGold =
        _state == _ImportState.organizing || _state == _ImportState.done;
    final fg = onGold
        ? AppTheme.obsidian
        : _state == _ImportState.error
        ? Colors.white
        : AppTheme.gold;
    final labelStyle = TextStyle(
      color: fg,
      fontWeight: FontWeight.w700,
      fontSize: 15,
    );
    switch (_state) {
      case _ImportState.idle:
        return Row(
          key: const ValueKey('idle'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.upload_file_rounded, color: fg, size: 20),
            const SizedBox(width: 9),
            Text('Add document', style: labelStyle),
          ],
        );
      case _ImportState.picked:
        return Row(
          key: const ValueKey('picked'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.description_outlined, color: fg, size: 20),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                _fileName ?? 'Document',
                style: labelStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      case _ImportState.importing:
        return Row(
          key: const ValueKey('importing'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.upload_file_rounded, color: fg, size: 20),
            const SizedBox(width: 9),
            Text('Adding… ${(_progress * 100).round()}%', style: labelStyle),
          ],
        );
      case _ImportState.organizing:
        return Row(
          key: const ValueKey('organizing'),
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
            ),
            const SizedBox(width: 9),
            Text('Organizing…', style: labelStyle),
          ],
        );
      case _ImportState.done:
        return Row(
          key: const ValueKey('done'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, color: fg, size: 21),
            const SizedBox(width: 9),
            Text('Added', style: labelStyle),
          ],
        );
      case _ImportState.error:
        return Row(
          key: const ValueKey('error'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, color: fg, size: 20),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                _error ?? 'Import failed',
                style: labelStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
    }
  }
}
