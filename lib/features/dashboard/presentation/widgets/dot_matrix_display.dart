import 'package:flutter/material.dart';

/// Renders large numeric telemetry in a crisp 5x7 dot-matrix LED display paired
/// with an aligned unit label, inspired by minimalist environmental gauges.
class DotMatrixDisplay extends StatelessWidget {
  const DotMatrixDisplay({
    super.key,
    required this.value,
    this.unit,
    this.dotSize = 4.2,
    this.dotGap = 2.0,
    this.color = Colors.white,
    this.unitStyle,
  });

  final String value;
  final String? unit;
  final double dotSize;
  final double dotGap;
  final Color color;
  final TextStyle? unitStyle;

  static const int _glyphCols = 5;
  static const int _glyphRows = 7;

  double get _cellPitch => dotSize + dotGap;

  double _glyphWidth(String ch) {
    if (ch == '.' || ch == ',') return 2 * _cellPitch;
    if (ch == ' ') return 3 * _cellPitch;
    return _glyphCols * _cellPitch;
  }

  double get _totalWidth {
    if (value.isEmpty) return 0;
    final letterGap = _cellPitch * 1.15;
    double width = 0;
    for (int i = 0; i < value.length; i++) {
      width += _glyphWidth(value[i]);
      if (i < value.length - 1) width += letterGap;
    }
    return width - dotGap;
  }

  double get _totalHeight => (_glyphRows * _cellPitch) - dotGap;

  @override
  Widget build(BuildContext context) {
    final semanticText = unit != null && unit!.isNotEmpty ? '$value $unit' : value;

    return Semantics(
      label: semanticText,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            CustomPaint(
              size: Size(
                _totalWidth.clamp(1.0, double.infinity),
                _totalHeight.clamp(1.0, double.infinity),
              ),
              painter: _DotMatrixPainter(
                text: value,
                dotSize: dotSize,
                dotGap: dotGap,
                color: color,
              ),
            ),
            if (unit != null && unit!.isNotEmpty) ...[
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  unit!,
                  style: unitStyle ??
                      TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.4,
                        color: color.withValues(alpha: 0.72),
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DotMatrixPainter extends CustomPainter {
  const _DotMatrixPainter({
    required this.text,
    required this.dotSize,
    required this.dotGap,
    required this.color,
  });

  final String text;
  final double dotSize;
  final double dotGap;
  final Color color;

  static const Map<String, List<String>> _glyphs = {
    '0': [
      '.###.',
      '#...#',
      '#..##',
      '#.#.#',
      '##..#',
      '#...#',
      '.###.',
    ],
    '1': [
      '..#..',
      '.##..',
      '..#..',
      '..#..',
      '..#..',
      '..#..',
      '.###.',
    ],
    '2': [
      '.###.',
      '#...#',
      '....#',
      '..##.',
      '.#...',
      '#....',
      '#####',
    ],
    '3': [
      '.###.',
      '#...#',
      '....#',
      '..##.',
      '....#',
      '#...#',
      '.###.',
    ],
    '4': [
      '...#.',
      '..##.',
      '.#.#.',
      '#..#.',
      '#####',
      '...#.',
      '...#.',
    ],
    '5': [
      '#####',
      '#....',
      '####.',
      '....#',
      '....#',
      '#...#',
      '.###.',
    ],
    '6': [
      '..##.',
      '.#...',
      '#....',
      '####.',
      '#...#',
      '#...#',
      '.###.',
    ],
    '7': [
      '#####',
      '....#',
      '...#.',
      '..#..',
      '.#...',
      '.#...',
      '.#...',
    ],
    '8': [
      '.###.',
      '#...#',
      '#...#',
      '.###.',
      '#...#',
      '#...#',
      '.###.',
    ],
    '9': [
      '.###.',
      '#...#',
      '#...#',
      '.####',
      '....#',
      '...#.',
      '.##..',
    ],
    '-': [
      '.....',
      '.....',
      '.....',
      '.###.',
      '.....',
      '.....',
      '.....',
    ],
    '.': [
      '..',
      '..',
      '..',
      '..',
      '..',
      '##',
      '##',
    ],
    ',': [
      '..',
      '..',
      '..',
      '..',
      '.#',
      '.#',
      '#.',
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final pitch = dotSize + dotGap;
    final letterGap = pitch * 1.15;
    final radius = Radius.circular(dotSize * 0.28);

    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final dotPaint = Paint()..color = color;

    double cursorX = 0;
    for (int i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == ' ') {
        cursorX += 3 * pitch + letterGap;
        continue;
      }
      final pattern = _glyphs[ch] ?? _glyphs['0']!;
      final cols = pattern.first.length;

      for (int r = 0; r < pattern.length; r++) {
        final row = pattern[r];
        for (int c = 0; c < cols; c++) {
          if (row[c] == '#') {
            final rect = Rect.fromLTWH(
              cursorX + c * pitch,
              r * pitch,
              dotSize,
              dotSize,
            );
            final rrect = RRect.fromRectAndRadius(rect, radius);
            canvas.drawRRect(rrect, glowPaint);
            canvas.drawRRect(rrect, dotPaint);
          }
        }
      }
      cursorX += cols * pitch + letterGap;
    }
  }

  @override
  bool shouldRepaint(covariant _DotMatrixPainter oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.dotSize != dotSize ||
      oldDelegate.dotGap != dotGap ||
      oldDelegate.color != color;
}
