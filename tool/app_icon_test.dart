// Regenerates the Windows icon from the in-app mark (lib/ui/theme/brand.dart):
//   flutter test tool/app_icon_test.dart
// Not under test/, so the normal test run leaves the icon alone. Set
// ICON_PREVIEW to a folder to also get a 512px PNG to look at.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:marksource/ui/theme/brand.dart';

/// An .ico holding PNG images (read by Windows Vista and later).
Uint8List _ico(Map<int, Uint8List> pngs) {
  final out = BytesBuilder();
  final header = ByteData(6)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, pngs.length, Endian.little);
  out.add(header.buffer.asUint8List());
  var offset = 6 + 16 * pngs.length;
  for (final MapEntry(key: px, value: png) in pngs.entries) {
    final entry = ByteData(16)
      ..setUint8(0, px >= 256 ? 0 : px)
      ..setUint8(1, px >= 256 ? 0 : px)
      ..setUint16(4, 1, Endian.little)
      ..setUint16(6, 32, Endian.little)
      ..setUint32(8, png.length, Endian.little)
      ..setUint32(12, offset, Endian.little);
    out.add(entry.buffer.asUint8List());
    offset += png.length;
  }
  for (final png in pngs.values) {
    out.add(png);
  }
  return out.toBytes();
}

void main() {
  testWidgets('write windows/runner/resources/app_icon.ico', (tester) async {
    await tester.runAsync(() async {
      final pngs = {
        for (final px in [16, 20, 24, 32, 40, 48, 64, 256])
          px: await brandIconPng(px),
      };
      File('windows/runner/resources/app_icon.ico')
          .writeAsBytesSync(_ico(pngs));
      final preview = Platform.environment['ICON_PREVIEW'];
      if (preview != null) {
        File('$preview/icon_512.png').writeAsBytesSync(await brandIconPng(512));
        File('$preview/icon_32.png').writeAsBytesSync(pngs[32]!);
      }
    });
  });
}
