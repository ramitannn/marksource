import 'dart:math' as math;

import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Full hue circle, red back to red.
const hueRing = [
  Color(0xFFFF0000),
  Color(0xFFFFFF00),
  Color(0xFF00FF00),
  Color(0xFF00FFFF),
  Color(0xFF0000FF),
  Color(0xFFFF00FF),
  Color(0xFFFF0000),
];

/// Any colour, picked on a wheel: angle is hue, distance from the centre is
/// saturation, the slider below is brightness. A hex box takes exact
/// values. Pops with 0xRRGGBB, or null on Cancel.
class ColorWheelDialog extends StatefulWidget {
  const ColorWheelDialog({super.key, this.initial});

  final int? initial;

  @override
  State<ColorWheelDialog> createState() => _ColorWheelDialogState();
}

class _ColorWheelDialogState extends State<ColorWheelDialog> {
  static const _size = 220.0;

  late HSVColor _hsv = HSVColor.fromColor(
    Color(0xFF000000 | (widget.initial ?? 0x61AFEF)),
  );
  late final _hex = TextEditingController(text: _hexOf(_hsv));

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  static int _rgb(HSVColor c) => c.toColor().toARGB32() & 0xFFFFFF;

  static String _hexOf(HSVColor c) =>
      _rgb(c).toRadixString(16).padLeft(6, '0').toUpperCase();

  void _set(HSVColor c, {bool fromHex = false}) {
    setState(() => _hsv = c);
    if (!fromHex) _hex.text = _hexOf(c);
  }

  void _pickAt(Offset local) {
    const r = _size / 2;
    final d = local - const Offset(r, r);
    var hue = d.direction * 180 / math.pi;
    if (hue < 0) hue += 360;
    final sat = (d.distance / r).clamp(0.0, 1.0);
    _set(_hsv.withHue(hue).withSaturation(sat));
  }

  void _typedHex(String text) {
    final t = text.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(t)) return;
    _set(
      HSVColor.fromColor(Color(0xFF000000 | int.parse(t, radix: 16))),
      fromHex: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    const r = _size / 2;
    final marker =
        Offset.fromDirection(_hsv.hue * math.pi / 180, _hsv.saturation * r) +
        const Offset(r, r);
    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Custom colour', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              key: const Key('color-wheel'),
              onPanDown: (d) => _pickAt(d.localPosition),
              onPanUpdate: (d) => _pickAt(d.localPosition),
              child: SizedBox(
                width: _size,
                height: _size,
                child: CustomPaint(
                  painter: _WheelPainter(value: _hsv.value),
                  child: Stack(
                    children: [
                      Positioned(
                        left: marker.dx - 8,
                        top: marker.dy - 8,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _hsv.toColor(),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(color: Colors.black54, blurRadius: 3),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Tooltip(
                  message: 'Brightness',
                  child: Icon(
                    Icons.brightness_6_outlined,
                    size: 18,
                    color: Palette.faint,
                  ),
                ),
                Expanded(
                  child: Slider(
                    key: const Key('color-brightness'),
                    value: _hsv.value,
                    onChanged: (v) => _set(_hsv.withValue(v)),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Container(
                  key: const Key('color-preview'),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _hsv.toColor(),
                    borderRadius: BorderRadius.circular(Radii.medium),
                    border: Border.all(color: Palette.border),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('color-hex'),
                    controller: _hex,
                    onChanged: _typedHex,
                    decoration: const InputDecoration(
                      prefixText: '#',
                      labelText: 'Hex',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('color-use'),
          onPressed: () => Navigator.pop(context, _rgb(_hsv)),
          child: const Text('Use colour'),
        ),
      ],
    );
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter({required this.value});

  /// Brightness, drawn as a dark veil over the wheel.
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    // One shared circular clip, layers drawn as plain rectangles inside it.
    // Three separately anti-aliased circles left a rim of hue showing
    // through the dark veil at low brightness.
    canvas
      ..save()
      ..clipPath(Path()..addOval(rect))
      ..drawRect(
        rect,
        Paint()
          ..shader = const SweepGradient(colors: hueRing).createShader(rect),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = const RadialGradient(
            colors: [Colors.white, Color(0x00FFFFFF)],
          ).createShader(rect),
      )
      // Hues stay faintly visible even at zero brightness, so the wheel
      // still shows where you are; the marker and preview show the true
      // colour.
      ..drawRect(
        rect,
        Paint()..color = Colors.black.withValues(alpha: (1 - value) * 0.8),
      )
      ..restore()
      ..drawCircle(
        c,
        r - 0.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Palette.border,
      );
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.value != value;
}
