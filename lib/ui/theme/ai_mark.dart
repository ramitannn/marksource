import 'package:material_ui/material_ui.dart';

/// The AI slipbox's own mark: a note slip with a small four-point spark at
/// its corner ("notes kept for the AI"). Drawn, not a font glyph, so it is
/// the app's own and not any company's logo. Sized and coloured like an
/// [Icon]: [color] defaults to the surrounding [IconTheme].
class AiMark extends StatelessWidget {
  const AiMark({super.key, this.size = 24, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _AiMarkPainter(
        color ?? IconTheme.of(context).color ?? const Color(0xFF888888),
      ),
    ),
  );
}

/// Stands in the icon slots (sidebar, Settings, guide) for the AI slipbox;
/// [sectionGlyph] draws [AiMark] in its place.
const aiSlipboxIcon = Icons.auto_awesome;

/// An [Icon] for [icon], or the [AiMark] for [aiSlipboxIcon].
Widget sectionGlyph(IconData icon, {double? size, Color? color}) =>
    icon == aiSlipboxIcon
    ? AiMark(size: size ?? 24, color: color)
    : Icon(icon, size: size, color: color);

class _AiMarkPainter extends CustomPainter {
  _AiMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Laid out on a 24-unit grid, like Material icons.
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    const spark = Offset(18, 6);

    canvas.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    // The slip, with two lines of text.
    canvas
      ..drawRRect(
        RRect.fromLTRBR(3.5, 8, 15.5, 21, const Radius.circular(2.2)),
        stroke,
      )
      ..drawLine(const Offset(7, 12.5), const Offset(12, 12.5), stroke)
      ..drawLine(const Offset(7, 16.5), const Offset(10.5, 16.5), stroke)
      // A clear ring so the spark stands apart from the slip's corner.
      ..drawCircle(spark, 6.2, Paint()..blendMode = BlendMode.clear);
    // The spark: four points, sides curving in, full enough to read at
    // 18px.
    const r = 5.0;
    const k = r * 0.2;
    final (x, y) = (spark.dx, spark.dy);
    final path = Path()
      ..moveTo(x, y - r)
      ..quadraticBezierTo(x + k, y - k, x + r, y)
      ..quadraticBezierTo(x + k, y + k, x, y + r)
      ..quadraticBezierTo(x - k, y + k, x - r, y)
      ..quadraticBezierTo(x - k, y - k, x, y - r)
      ..close();
    canvas
      ..drawPath(path, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(_AiMarkPainter old) => old.color != color;
}
