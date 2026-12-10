/// Building blocks shared by the section pages.
library;

import 'package:marksource/ui/look/theme.dart';
import 'package:material_ui/material_ui.dart';

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.count,
    this.subtitle,
    this.action,
    this.stackAction = true,
    this.countAccent = false,
    this.titleTrailing,
  });

  /// A small icon button at the right end of the title row, which stays
  /// there however narrow the pane (New folder).
  final Widget? titleTrailing;

  /// The count as an accent pill: a queue to work through (the inbox).
  final bool countAccent;

  final String title;
  final int? count;
  final String? subtitle;

  /// Optional button at the right of the title row.
  final Widget? action;

  /// False for small icon buttons, which fit beside the title at any width.
  final bool stackAction;

  /// Below this width a wide action (a labelled button) moves under the
  /// title instead of squeezing it.
  static const _stackBelow = 340.0;

  @override
  Widget build(BuildContext context) {
    final titleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        // Title gives way first when the pane is narrow.
        Flexible(
          child: Text(
            title,
            style: TextStyles.pageTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 8),
          if (countAccent && count! > 0)
            Container(
              key: const Key('page-count-pill'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(
                color: Palette.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(Radii.large),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: TextSize.meta,
                  fontWeight: FontWeight.w600,
                  color: Palette.accent,
                ),
              ),
            )
          else
            Text(
              '$count',
              style: TextStyles.meta.copyWith(fontSize: TextSize.large),
            ),
        ],
      ],
    );
    final head = titleTrailing == null
        ? titleRow
        : Row(
            children: [
              Expanded(child: titleRow),
              SizedBox(
                width: 36,
                height: 28,
                child: OverflowBox(maxHeight: 40, child: titleTrailing),
              ),
            ],
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
      child: LayoutBuilder(
        builder: (context, c) {
          final stacked =
              stackAction && action != null && c.maxWidth < _stackBelow;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stacked) ...[
                head,
                const SizedBox(height: 8),
                action!,
              ] else
                Row(
                  children: [
                    // Title and count take the spare room, so the action
                    // sits at the right edge.
                    Expanded(child: head),
                    if (action != null) ...[const SizedBox(width: 8), action!],
                  ],
                ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: TextStyles.body),
              ],
            ],
          );
        },
      ),
    );
  }
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    child: Text(text, style: TextStyles.body),
  );
}
