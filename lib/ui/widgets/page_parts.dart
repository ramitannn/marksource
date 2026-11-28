/// Building blocks shared by the section pages.
library;

import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/ui/theme.dart';

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.count,
    this.subtitle,
    this.action,
    this.stackAction = true,
  });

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
          Text('$count', style: TextStyles.meta.copyWith(fontSize: 14)),
        ],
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
                titleRow,
                const SizedBox(height: 8),
                action!,
              ] else
                Row(
                  children: [
                    // Title and count take the spare room, so the action
                    // sits at the right edge.
                    Expanded(child: titleRow),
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
