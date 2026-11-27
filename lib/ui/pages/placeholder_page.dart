import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.text,
  });

  final String title;
  final String subtitle;
  final String text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHeader(title: title, subtitle: subtitle),
      EmptyMessage(text),
    ],
  );
}
