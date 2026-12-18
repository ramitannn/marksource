import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/capture_drops.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/app_config.dart';
import 'package:marksource/platform/store.dart';

import '../../tool/ms_cli/bin/ms.dart' as ms;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ms_cli'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('the CLI finds the same slipbox as the app', () {
    expect(
      ms.slipboxDir().path,
      AppConfig.system()?.vaultPath ?? VaultStore.defaultDir().path,
    );
  });

  test('add drops a file the app turns into a fleeting note', () {
    final store = VaultStore(dir);
    ms.addDrop(dir, 'Rewriting forces understanding.');
    final drop = store.pendingDrops().single;
    expect(store.captureDir.listSync().whereType<File>(), hasLength(1));
    final vault = Vault();
    CaptureDrop.parse(drop.readAsStringSync()).applyTo(vault);
    expect(vault.inbox().single.body, 'Rewriting forces understanding.');
  });

  test('find matches note text in Notes/, any case', () {
    final sub = Directory('${dir.path}/Notes/Calculus')
      ..createSync(recursive: true);
    File('${sub.path}/a.md').writeAsStringSync('The Washer method');
    File('${sub.path}/b.md').writeAsStringSync('Disks');
    final hits = ms.find(dir, 'washer');
    expect(hits, hasLength(1));
    expect(hits.single, endsWith('a.md'));
    expect(ms.find(Directory('${dir.path}/none'), 'x'), isEmpty);
  });
}
