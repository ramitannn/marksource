/// Note and keyword colours: a fixed set of swatches and the picker menu.
library;

import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/look/color_wheel.dart';
import 'package:marksource/ui/look/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Preset colours, chosen to read on the grey-dark surfaces and to stay
/// distinct from each other in the graph. A fixed set needs no picker
/// package and keeps the graph legible.
abstract final class Swatches {
  static const all = <(String, int)>[
    ('Red', 0xE06C75),
    ('Orange', 0xE0925A),
    ('Yellow', 0xE5C07B),
    ('Green', 0x98C379),
    ('Teal', 0x56B6C2),
    ('Blue', 0x61AFEF),
    ('Purple', 0xC678DD),
    ('Pink', 0xE88BB4),
    ('Slate', 0x8A93A6),
  ];

  static String? nameOf(int? rgb) {
    for (final (name, v) in all) {
      if (v == rgb) return name;
    }
    return null;
  }
}

Color fromRgb(int rgb) => Color(0xFF000000 | rgb);

extension VaultColors on Vault {
  /// Colour to draw [note] in, or null for the neutral default.
  Color? displayColor(Note note) {
    final c = colorOf(note);
    return c == null ? null : fromRgb(c);
  }
}

/// Opens a small menu of swatches plus "No colour". [trigger] builds the
/// button and gets the callback that opens or closes the menu.
class ColorMenu extends StatelessWidget {
  const ColorMenu({
    super.key,
    required this.current,
    required this.onPick,
    required this.trigger,
    this.noneLabel = 'No colour',
  });

  final int? current;

  /// Tooltip of the swatch that clears the colour.
  final String noneLabel;
  final ValueChanged<int?> onPick;
  final Widget Function(VoidCallback toggle) trigger;

  @override
  Widget build(BuildContext context) {
    // The wheel opens from this widget's context: the menu's own context is
    // gone once the menu closes.
    final outer = context;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Palette.raised),
        side: WidgetStatePropertyAll(BorderSide(color: Palette.border)),
        padding: WidgetStatePropertyAll(EdgeInsets.all(10)),
      ),
      builder: (context, controller, _) => trigger(
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
      menuChildren: [
        Builder(
          builder: (context) => ColorSwatches(
            current: current,
            onPick: onPick,
            noneLabel: noneLabel,
            dialogContext: outer,
            onClose: () => MenuController.maybeOf(context)?.close(),
          ),
        ),
      ],
    );
  }
}

/// The swatches, Custom (the wheel) and "No colour", for any menu: picking
/// one calls [onClose] then [onPick]. The wheel opens from [dialogContext],
/// which must outlive the menu.
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({
    super.key,
    required this.current,
    required this.onPick,
    required this.dialogContext,
    required this.onClose,
    this.noneLabel = 'No colour',
  });

  final int? current;
  final ValueChanged<int?> onPick;
  final BuildContext dialogContext;
  final VoidCallback onClose;
  final String noneLabel;

  @override
  Widget build(BuildContext context) {
    final custom = current != null && Swatches.nameOf(current) == null;
    void pick(int? v) {
      onClose();
      onPick(v);
    }

    Future<void> wheel() async {
      onClose();
      final picked = await showDialog<int>(
        context: dialogContext,
        builder: (_) => ColorWheelDialog(initial: current),
      );
      if (picked != null) onPick(picked);
    }

    return SizedBox(
      width: 6 * 30,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (name, v) in Swatches.all)
            _Dot(
              key: Key('swatch-${name.toLowerCase()}'),
              tooltip: name,
              color: fromRgb(v),
              selected: current == v,
              onTap: () => pick(v),
            ),
          Tooltip(
            message: 'Custom colour',
            child: InkWell(
              key: const Key('swatch-custom'),
              customBorder: const CircleBorder(),
              onTap: wheel,
              child: Container(
                width: 24,
                height: 24,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const SweepGradient(colors: hueRing),
                  border: custom
                      ? Border.all(color: Palette.text, width: 2)
                      : null,
                ),
                child: custom
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: fromRgb(current!),
                        ),
                      )
                    : null,
              ),
            ),
          ),
          _Dot(
            key: const Key('swatch-none'),
            tooltip: noneLabel,
            color: null,
            selected: current == null,
            onTap: () => pick(null),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    super.key,
    required this.tooltip,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String tooltip;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(
              color: selected ? Palette.text : Palette.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: color == null
              ? Icon(Icons.block, size: 14, color: Palette.faint)
              : null,
        ),
      ),
    );
  }
}

/// Small filled circle, or an outline when there is no colour.
class ColorDot extends StatelessWidget {
  const ColorDot({super.key, required this.color, this.size = 10});

  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: color == null ? Border.all(color: Palette.faint) : null,
    ),
  );
}
