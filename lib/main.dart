import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/core/demo_data.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/shell.dart';

void main() {
  runApp(ZettelApp(state: AppState(demoVault())));
}

class ZettelApp extends StatelessWidget {
  const ZettelApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zettel',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Shell(state: state),
    );
  }
}
