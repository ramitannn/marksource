/// Shared look of the AI vault: kind colours and icons, entry colours, and
/// the vault's mark.
library;

import 'package:marksource/core/ai_vault.dart';
import 'package:marksource/ui/theme/ai_mark.dart';
import 'package:marksource/ui/theme/colors.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Default colour per kind, so the list and the graph read at a glance.
const aiKindColors = {
  AiKind.knowledge: 0x61AFEF,
  AiKind.rule: 0xE5C07B,
  AiKind.aboutMe: 0xE88BB4,
  AiKind.project: 0x98C379,
  AiKind.reference: 0x56B6C2,
};

IconData aiKindIcon(AiKind k) => switch (k) {
  AiKind.knowledge => Icons.lightbulb_outline,
  AiKind.rule => Icons.rule,
  AiKind.aboutMe => Icons.person_outline,
  AiKind.project => Icons.flag_outlined,
  AiKind.reference => Icons.link,
};

/// An entry's colour: its first coloured tag, else its kind's colour.
Color aiEntryColor(AiVault ai, AiEntry e) =>
    fromRgb(ai.colorOf(e) ?? aiKindColors[e.kind]!);

Color? aiTagColor(AiVault ai, String tag) => switch (ai.tagColor(tag)) {
  final c? => fromRgb(c),
  null => null,
};

/// The AI slipbox's badge: [AiMark] in a rounded square. The app's own
/// drawing; the Claude logo is Anthropic's trademark and is not used here.
class AiBadge extends StatelessWidget {
  const AiBadge({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Palette.raised,
      borderRadius: BorderRadius.circular(size * 0.28),
      border: Border.all(color: Palette.line),
    ),
    child: Center(
      child: AiMark(size: size * 0.62, color: Palette.accent),
    ),
  );
}

/// Token cost colour: fine, getting long, too long.
Color tokenColor(int tokens) => tokens > 3000
    ? Palette.danger
    : tokens > 1000
    ? Palette.warning
    : Palette.faint;
