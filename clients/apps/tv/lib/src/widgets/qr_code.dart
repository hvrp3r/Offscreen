import 'package:flutter/widgets.dart';

/// Draws the modules of a QR code, one string of 0 and 1 per row.
class QrCode extends StatelessWidget {
  const QrCode({required this.rows, this.size = 220, super.key});

  final List<String> rows;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _QrPainter(rows));
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.rows);

  /// The light border a reader needs, in modules.
  static const _margin = 4;

  final List<String> rows;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final module = size.width / (rows.length + 2 * _margin);
    final dark = Paint()
      ..color = const Color(0xFF000000)
      // No seam between two neighbouring modules.
      ..isAntiAlias = false;
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        if (rows[y][x] != '1') continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (x + _margin) * module,
            (y + _margin) * module,
            module,
            module,
          ),
          dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.rows != rows;
}
