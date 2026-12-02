import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:marksource/core/vault.dart';

void main() {
  test('note colour wins over keyword colour; clearing falls back', () {
    final v = Vault();
    final n = v.capture('thought');
    v.addKeywords(n.id, ['Learning', 'writing']);
    expect(v.colorOf(n), isNull);

    v.setKeywordColor('WRITING', 0x61AFEF);
    expect(v.keywordColor('writing'), 0x61AFEF);
    expect(v.colorOf(n), 0x61AFEF);

    v.setKeywordColor('learning', 0x98C379);
    expect(v.colorOf(n), 0x98C379, reason: 'first coloured keyword wins');

    v.setNoteColor(n.id, 0xE06C75);
    expect(v.colorOf(n), 0xE06C75);

    v.setNoteColor(n.id, null);
    v.setKeywordColor('learning', null);
    expect(v.colorOf(n), 0x61AFEF);
    expect(v.allKeywords, ['learning', 'writing']);
  });

  test('bad colours are refused', () {
    final v = Vault();
    final n = v.capture('x');
    expect(
      () => v.setNoteColor(n.id, 0x1000000),
      throwsA(isA<VaultRuleError>()),
    );
    expect(
      () => v.setKeywordColor('  ', 0x111111),
      throwsA(isA<VaultRuleError>()),
    );
  });

  test('colours survive a save and load; malformed ones are dropped', () {
    final v = Vault();
    final n = v.capture('x');
    v.setNoteColor(n.id, 0x0000ff);
    v.setKeywordColor('later', 0xC678DD);

    final json = jsonDecode(jsonEncode(v.toJson())) as Map<String, Object?>;
    final back = Vault.fromJson(json);
    expect(back.byId(n.id)!.color, 0x0000ff);
    expect(back.keywordColor('later'), 0xC678DD);

    final notes = json['notes']! as List;
    (notes.first as Map<String, Object?>)['color'] = 'blue';
    json['keywordColors'] = {'later': 42, 'ok': '#00ff00'};
    final lenient = Vault.fromJson(json);
    expect(lenient.byId(n.id)!.color, isNull);
    expect(lenient.keywordColors, {'ok': 0x00ff00});
  });
}
