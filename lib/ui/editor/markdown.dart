// flutter_markdown_plus is built on the SDK's deprecated package:flutter/material
// copy, which cannot see the material_ui theme. So the reader is wrapped in
// that library's own Theme and given a complete style sheet. Revisit when the
// package moves to material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/material.dart' as fm;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:marksource/core/note_links.dart';
import 'package:marksource/ui/editor/code_block.dart';
import 'package:marksource/ui/editor/math.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

TextStyle get _mono => TextStyle(
  fontFamily: TextStyles.mono,
  fontFamilyFallback: TextStyles.monoFallback,
  fontSize: TextSize.large,
  color: Palette.text,
);

MarkdownStyleSheet _buildSheet() => MarkdownStyleSheet(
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
  blockquoteDecoration: BoxDecoration(
    border: Border(left: BorderSide(color: Palette.accent, width: 2)),
  ),
  code: _mono.copyWith(backgroundColor: Palette.raised),
  codeblockPadding: const EdgeInsets.all(14),
  codeblockDecoration: BoxDecoration(
    color: Palette.rail,
    borderRadius: BorderRadius.circular(Radii.medium),
    border: Border.all(color: Palette.line),
  ),
  horizontalRuleDecoration: BoxDecoration(
    border: Border(top: BorderSide(color: Palette.line)),
  ),
  checkbox: TextStyles.reading.copyWith(color: Palette.muted),
  tableHead: TextStyles.reading.copyWith(fontWeight: FontWeight.w700),
  tableBody: TextStyles.reading,
  tableBorder: fm.TableBorder.all(color: Palette.border),
  tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
);

fm.ThemeData _buildFallbackTheme() => fm.ThemeData(
  brightness: Palette.isDark ? fm.Brightness.dark : fm.Brightness.light,
  colorScheme: (Palette.isDark ? fm.ColorScheme.dark : fm.ColorScheme.light)(
    primary: Palette.accent,
    surface: Palette.paper,
    onSurface: Palette.text,
  ),
);

// The style sheet and theme are built once per colour theme, not per
// paragraph: the live editor renders many views at once.
int _builtFor = -1;
MarkdownStyleSheet? _sheetCache;
fm.ThemeData? _themeCache;

void _refresh() {
  if (_builtFor == Palette.version) return;
  _builtFor = Palette.version;
  _sheetCache = _buildSheet();
  _themeCache = _buildFallbackTheme();
}

MarkdownStyleSheet get _sheet {
  _refresh();
  return _sheetCache!;
}

fm.ThemeData get _fallbackTheme {
  _refresh();
  return _themeCache!;
}

final _imageLine = RegExp(r'^\s*!\[[^\]]*\]\(.*\)\s*$');

/// Gives every line that holds only an image a blank line before and
/// after, so it renders as its own block (a figure) instead of sitting
/// inside the neighbouring paragraph. Code fences are left alone. Display
/// only: the stored text is not changed.
String isolateImages(String md) {
  final out = <String>[];
  var inFence = false;
  var afterImage = false;
  for (final line in md.split('\n')) {
    if (line.trimLeft().startsWith('```')) inFence = !inFence;
    final isImage = !inFence && _imageLine.hasMatch(line);
    final blank = line.trim().isEmpty;
    if ((isImage || (afterImage && !blank)) &&
        out.isNotEmpty &&
        out.last.trim().isNotEmpty) {
      out.add('');
    }
    out.add(line);
    afterImage = isImage;
  }
  return out.join('\n');
}

/// Renders a note body as Markdown. Selection comes from the surrounding
/// [SelectionArea] (material_ui), not the package's own selectable mode.
class MarkdownView extends StatelessWidget {
  const MarkdownView(
    this.data, {
    super.key,
    this.resolvePath,
    this.onOpen,
    this.selectable = true,
    this.quietMath = false,
  });

  /// Half-typed LaTeX shows faint, not red (the live preview while typing).
  final bool quietMath;

  /// False in the live editor, where a click on the text means "edit this
  /// paragraph" rather than "start selecting".

  final String data;

  /// Turns a stored relative path (`files/x.png`) into an absolute one.
  final String Function(String)? resolvePath;

  /// Opens a clicked link: a note link (`note:<id>`) and a web address as
  /// is, a file link (a PDF in the vault) as an absolute path. Links do
  /// nothing when null.
  final void Function(String target)? onOpen;

  final bool selectable;

  void _tapLink(String text, String? href, String title) {
    final open = onOpen;
    if (open == null || href == null || href.isEmpty) return;
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    if (uri.scheme == noteLinkScheme ||
        uri.scheme == 'http' ||
        uri.scheme == 'https') {
      open(href);
    } else if (uri.scheme == 'file') {
      open(uri.toFilePath());
    } else if (!uri.hasScheme) {
      final rel = Uri.decodeFull(uri.path);
      open(resolvePath?.call(rel) ?? rel);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = MarkdownBody(
      data: isolateImages(data),
      styleSheet: _sheet,
      onTapLink: _tapLink,
      // A single Enter is a new line, as typed (Obsidian's default), not
      // the space standard Markdown turns it into.
      softLineBreak: true,
      blockSyntaxes: [BlockMathSyntax()],
      inlineSyntaxes: [InlineMathSyntax()],
      builders: {
        'math': InlineMathBuilder(quiet: quietMath),
        'mathblock': BlockMathBuilder(quiet: quietMath),
        'pre': CodeBlockBuilder(),
      },
      imageBuilder: (uri, title, alt) => NoteImage(
        uri: uri,
        alt: alt,
        caption: title,
        resolvePath: resolvePath,
      ),
    );
    return fm.Theme(
      data: _fallbackTheme,
      child: selectable ? SelectionArea(child: body) : body,
    );
  }
}

/// Image inside a note. Replaces the package default, which shows nothing at
/// all for a missing file; here a missing or unreadable image says so.
class NoteImage extends StatelessWidget {
  const NoteImage({
    super.key,
    required this.uri,
    this.alt,
    this.caption,
    this.resolvePath,
  });

  final Uri uri;
  final String? alt;

  /// Figure caption, from the Markdown image title (`![a](x.png "Caption")`).
  final String? caption;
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
      image = file.path.toLowerCase().endsWith('.svg')
          ? SvgPicture.file(
              file,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _missing(),
            )
          : Image.file(
              file,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _missing(),
            );
    }
    final framed = ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: _maxHeight),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.medium),
        child: image,
      ),
    );
    final c = caption?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: c.isEmpty
          ? framed
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                framed,
                const SizedBox(height: 6),
                Text(
                  c,
                  key: const Key('figure-caption'),
                  style: TextStyles.body.copyWith(fontStyle: FontStyle.italic),
                ),
              ],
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
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(color: Palette.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, size: 18, color: Palette.faint),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Image not found: $name',
              style: TextStyles.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
