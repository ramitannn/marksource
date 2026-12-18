import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/main.dart';
import 'package:marksource/ui/settings/licences_dialog.dart';
import 'package:material_ui/material_ui.dart';

const _bsd =
    'Redistribution and use in source and binary forms are permitted\n'
    'provided that the following conditions are met:\n'
    '  * Redistributions of source code must retain the above copyright\n'
    '    notice.';

void main() {
  setUpAll(() {
    LicenseRegistry.addLicense(
      () => Stream.fromIterable([
        const LicenseEntryWithLineBreaks(['zz_sample_pkg'], _bsd),
        const LicenseEntryWithLineBreaks(['aa_other_pkg'], 'MIT text'),
      ]),
    );
  });

  test('licence text keeps its own line breaks and indentation', () {
    const entry = LicenseEntryWithLineBreaks(['x'], '$_bsd\n\n');
    expect(licenceText(entry), _bsd);
  });

  testWidgets('Settings > About opens licences in the app look: list, '
      'search, text as written, Esc closes', (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState(Vault())..openSettings();
    await tester.pumpWidget(MarksourceApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-cat-about')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('about-licences')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('about-licences')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('licences-window')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('licences-search')), 'zz_s');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('licence-zz_sample_pkg')), findsOneWidget);
    expect(find.byKey(const Key('licence-aa_other_pkg')), findsNothing);
    await tester.tap(find.byKey(const Key('licence-zz_sample_pkg')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('licence-title'))).data,
      'zz_sample_pkg',
    );
    expect(find.text(_bsd), findsOneWidget, reason: 'not re-flowed');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('licences-window')), findsNothing);
    expect(state.settingsOpen, isTrue, reason: 'Settings stays open');
  });
}
