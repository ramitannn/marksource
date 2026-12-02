import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:marksource/ui/look/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The app's name wherever the interface shows it (the package is
/// `marksource`). `ZettelApp` and `%APPDATA%\Zettel` keep the old name so
/// existing settings still open.
const appName = 'Marksource';

/// The mark: an open slipbox seen from the front, cards standing in it, one
/// flagged with a tab, a label holder and pull on the drawer front.
///
/// Line drawing in [line] over [fill] (each shape is filled first so nearer
/// cards hide farther ones), the tab in [tab]. Defaults follow the theme.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 24, this.line, this.fill, this.tab});

  final double size;
  final Color? line;
  final Color? fill;
  final Color? tab;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: BrandMarkPainter(
        line: line ?? Palette.text,
        fill: fill ?? Palette.surface,
        tab: tab ?? Palette.accent,
      ),
    ),
  );
}

/// Draws [BrandMark] into any square; used for the Windows icon too.
class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({
    required this.line,
    required this.fill,
    required this.tab,
  });

  final Color line;
  final Color fill;
  final Color tab;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 24 x 24 grid, scaled to fit.
    final s = size.shortestSide / 24;
    canvas.scale(s);
    // Hairlines vanish at title bar size, so the stroke never drops below
    // about one device pixel.
    final width = (1.2 * s).clamp(1.0, double.infinity) / s;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final paper = Paint()..color = fill;

    void shape(RRect r) {
      canvas
        ..drawRRect(r, paper)
        ..drawRRect(r, stroke);
    }

    RRect card(double left, double top, double right) =>
        RRect.fromLTRBR(left, top, right, 15, const Radius.circular(1.4));

    // Cards, back to front, each a little lower and further right.
    shape(card(4.5, 3, 15.5));
    shape(card(6.5, 5.5, 17.5));
    // The tab marks the front card: it rises from behind its top edge.
    canvas.drawRRect(
      RRect.fromLTRBR(14.2, 5.2, 18.4, 9.5, const Radius.circular(1)),
      Paint()..color = tab,
    );
    shape(card(8.5, 8, 19.5));

    // Drawer front.
    shape(RRect.fromLTRBR(2, 11, 22, 21.5, const Radius.circular(2)));
    // Label holder, and the pull under it once there is room to read it.
    canvas.drawRRect(
      RRect.fromLTRBR(8.5, 13, 15.5, 15.2, const Radius.circular(0.8)),
      stroke,
    );
    if (size.shortestSide >= 28) {
      canvas.drawArc(
        const Rect.fromLTRB(10.5, 16, 13.5, 19),
        0,
        3.1416,
        false,
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(BrandMarkPainter old) =>
      old.line != line || old.fill != fill || old.tab != tab;
}

// The app icon's own colours (fixed, not the theme's): Grey's surface and
// text, and the red tab from the original sketch.
const _iconGround = Color(0xFF25262A);
const _iconLine = Color(0xFFE6E6E8);
const _iconTab = Color(0xFFE0645A);

/// The app icon as a [px]-square PNG: the mark on a dark rounded square.
/// The Windows icon (tool/app_icon_test.dart) and the tray icon both come
/// from here, so they always match.
Future<Uint8List> brandIconPng(int px) =>
    _brandIcon(px, _iconGround, _iconLine, _iconTab, ui.ImageByteFormat.png);

/// The mark in the current theme's colours as raw [px]-square RGBA pixels
/// (straight alpha), for the tray icon, which follows the theme: drawn on
/// the theme's surface in its text colour, the tab in the accent.
Future<Uint8List> themedIconRgba(int px) => _brandIcon(
  px,
  Palette.surface,
  Palette.text,
  Palette.accent,
  ui.ImageByteFormat.rawStraightRgba,
);

Future<Uint8List> _brandIcon(
  int px,
  Color ground,
  Color line,
  Color tab,
  ui.ImageByteFormat format,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final side = px.toDouble();
  canvas.drawRRect(
    RRect.fromLTRBR(0, 0, side, side, Radius.circular(side * 0.22)),
    Paint()..color = ground,
  );
  final inset = side * 0.12;
  canvas.translate(inset, inset);
  BrandMarkPainter(
    line: line,
    fill: ground,
    tab: tab,
  ).paint(canvas, Size.square(side - inset * 2));
  final image = await recorder.endRecording().toImage(px, px);
  final data = await image.toByteData(format: format);
  image.dispose();
  return data!.buffer.asUint8List();
}
