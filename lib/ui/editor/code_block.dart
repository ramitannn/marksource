// flutter_markdown_plus types come from the deprecated Material copy; see
// markdown.dart.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A fenced code block (```): the language, if one follows the opening
/// fence, and a copy button over the code, which keeps its indentation and
/// scrolls sideways instead of wrapping. The box itself (background,
/// border) comes from the style sheet's `codeblockDecoration`.
class CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final code = element.children?.whereType<md.Element>().firstOrNull;
    final cls = code?.attributes['class'] ?? '';
    final language = cls.startsWith('language-') ? cls.substring(9) : '';
    // A tab shows as four spaces; a trailing newline adds no empty line.
    final text = element.textContent
        .replaceAll('\t', '    ')
        .replaceFirst(RegExp(r'\n$'), '');
    return CodeBox(code: text, language: language);
  }
}

class CodeBox extends StatelessWidget {
  const CodeBox({super.key, required this.code, this.language = ''});

  final String code;
  final String language;

  @override
  Widget build(BuildContext context) {
    final mono = TextStyle(
      fontFamily: TextStyles.mono,
      fontFamilyFallback: TextStyles.monoFallback,
      fontSize: TextSize.large,
      height: 1.45,
      color: Palette.text,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Palette.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  language.isEmpty ? 'Code' : language,
                  key: const Key('code-language'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: TextStyles.mono,
                    fontFamilyFallback: TextStyles.monoFallback,
                    fontSize: TextSize.meta,
                    color: Palette.faint,
                  ),
                ),
              ),
              _CopyButton(code: code),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Text(code, key: const Key('code-text'), style: mono),
        ),
      ],
    );
  }
}

class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.code});

  final String code;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('code-copy'),
    tooltip: _copied ? 'Copied' : 'Copy code',
    visualDensity: VisualDensity.compact,
    iconSize: 16,
    color: _copied ? Palette.accent : Palette.muted,
    onPressed: _copy,
    icon: Icon(_copied ? Icons.check : Icons.copy_outlined),
  );
}
