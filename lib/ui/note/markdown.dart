// flutter_markdown_plus is built on the SDK's deprecated package:flutter/material
// copy, which cannot see the material_ui theme. So the reader is wrapped in
// that library's own Theme and given a complete style sheet. Revisit when the
// package moves to material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart' as fm;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'package:zettel_app/ui/theme.dart';

const _mono = TextStyle(
  fontFamily: 'Consolas',
  fontFamilyFallback: ['Menlo', 'DejaVu Sans Mono', 'Liberation Mono'],
  fontSize: 14.5,
  color: Palette.text,
);

final _sheet = MarkdownStyleSheet(
  p: TextStyles.reading,
  a: TextStyles.reading.copyWith(
    color: Palette.accent,
    decoration: TextDecoration.underline,
  ),
  em: const TextStyle(fontStyle: FontStyle.italic),
  strong: const TextStyle(fontWeight: FontWeight.w700),
  del: const TextStyle(decoration: TextDecoration.lineThrough),
  h1: TextStyles.noteTitle.copyWith(fontSize: 24),
  h2: TextStyles.noteTitle.copyWith(fontSize: 21),
  h3: TextStyles.noteTitle.copyWith(fontSize: 18),
  h4: TextStyles.reading.copyWith(fontWeight: FontWeight.w700),
  h5: TextStyles.reading.copyWith(fontWeight: FontWeight.w700),
  h6: TextStyles.reading.copyWith(fontWeight: FontWeight.w700),
  h1Padding: const EdgeInsets.only(top: 8),
  h2Padding: const EdgeInsets.only(top: 8),
  h3Padding: const EdgeInsets.only(top: 6),
  blockSpacing: 14,
  listIndent: 24,
  listBullet: TextStyles.reading.copyWith(color: Palette.muted),
  blockquote: TextStyles.reading.copyWith(color: Palette.muted),
  blockquotePadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
  blockquoteDecoration: const BoxDecoration(
    border: Border(left: BorderSide(color: Palette.accent, width: 2)),
  ),
  code: _mono.copyWith(backgroundColor: Palette.raised),
  codeblockPadding: const EdgeInsets.all(14),
  codeblockDecoration: BoxDecoration(
    color: Palette.rail,
    borderRadius: BorderRadius.circular(6),
    border: Border.all(color: Palette.border),
  ),
  horizontalRuleDecoration: const BoxDecoration(
    border: Border(top: BorderSide(color: Palette.border)),
  ),
  checkbox: TextStyles.reading.copyWith(color: Palette.muted),
  tableHead: TextStyles.reading.copyWith(fontWeight: FontWeight.w700),
  tableBody: TextStyles.reading,
  tableBorder: fm.TableBorder.all(color: Palette.border),
  tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
);

final _fallbackTheme = fm.ThemeData(
  brightness: fm.Brightness.dark,
  colorScheme: const fm.ColorScheme.dark(
    primary: Palette.accent,
    surface: Palette.paper,
    onSurface: Palette.text,
  ),
);

/// Renders a note body as Markdown. Selection comes from the surrounding
/// [SelectionArea] (material_ui), not the package's own selectable mode.
class MarkdownView extends StatelessWidget {
  const MarkdownView(this.data, {super.key, this.resolvePath});

  final String data;

  /// Turns a stored relative path (`files/x.png`) into an absolute one.
  final String Function(String)? resolvePath;

  @override
  Widget build(BuildContext context) {
    return fm.Theme(
      data: _fallbackTheme,
      child: SelectionArea(
        child: MarkdownBody(
          data: data,
          styleSheet: _sheet,
          imageBuilder: (uri, title, alt) =>
              NoteImage(uri: uri, alt: alt, resolvePath: resolvePath),
        ),
      ),
    );
  }
}

/// Image inside a note. Replaces the package default, which shows nothing at
/// all for a missing file; here a missing or unreadable image says so.
class NoteImage extends StatelessWidget {
  const NoteImage({super.key, required this.uri, this.alt, this.resolvePath});

  final Uri uri;
  final String? alt;
  final String Function(String)? resolvePath;

  static const _maxHeight = 480.0;

  @override
  Widget build(BuildContext context) {
    final Widget image;
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      image = Image.network(
        uri.toString(),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => _missing(),
      );
    } else {
      final File file;
      try {
        if (uri.hasScheme) {
          file = File.fromUri(uri);
        } else {
          // Relative: an image imported into the vault (files/x.png).
          final rel = Uri.decodeFull(uri.path);
          file = File(resolvePath?.call(rel) ?? rel);
        }
      } catch (_) {
        return _missing();
      }
      // Sync check so a missing file shows the message straight away instead
      // of a blank gap until the async load fails.
      if (!file.existsSync()) return _missing();
      image = Image.file(
        file,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => _missing(),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: _maxHeight),
        child: ClipRRect(borderRadius: BorderRadius.circular(6), child: image),
      ),
    );
  }

  Widget _missing() {
    final name = (alt != null && alt!.isNotEmpty)
        ? alt!
        : uri.pathSegments.isEmpty
        ? uri.toString()
        : Uri.decodeComponent(uri.pathSegments.last);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.broken_image_outlined,
            size: 18,
            color: Palette.faint,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Image not found: $name',
              style: TextStyles.body,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
