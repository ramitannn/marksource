import 'dart:io' show FileSystemException;

import 'package:marksource/app_state.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the Add source dialog (also Ctrl+Shift+N, from any screen).
Future<void> showAddSourceDialog(BuildContext context, AppState state) =>
    showDialog<void>(
      context: context,
      builder: (_) => AddSourceDialog(state: state),
    );

class AddSourceButton extends StatelessWidget {
  const AddSourceButton({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      key: const Key('add-source'),
      onPressed: () => showAddSourceDialog(context, state),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Add reference note'),
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.text,
        side: BorderSide(color: Palette.line),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

/// Bibliographic record for one source, optionally with its PDF. Choosing a
/// PDF first fills the title from the file name.
class AddSourceDialog extends StatefulWidget {
  const AddSourceDialog({super.key, required this.state});

  final AppState state;

  @override
  State<AddSourceDialog> createState() => _AddSourceDialogState();
}

class _AddSourceDialogState extends State<AddSourceDialog> {
  final _title = TextEditingController();
  final _author = TextEditingController();
  final _year = TextEditingController();
  final _type = TextEditingController(text: 'article');
  final _key = TextEditingController();
  String? _pdfPath;
  String? _error;
  bool _keyEdited = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _author, _year]) {
      c.addListener(_onFieldChanged);
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _author, _year, _type, _key]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onFieldChanged() {
    if (!_keyEdited) _key.text = suggestCitationKey(_author.text, _year.text);
    setState(() {});
  }

  bool get _canSave =>
      _title.text.trim().isNotEmpty &&
      _author.text.trim().isNotEmpty &&
      _key.text.trim().isNotEmpty;

  Future<void> _choosePdf() async {
    final path = await widget.state.files.pickPdf();
    if (path == null || !mounted) return;
    setState(() => _pdfPath = path);
    if (_title.text.trim().isEmpty) _title.text = titleFromFileName(path);
  }

  void _save() {
    if (!_canSave) return;
    final year = int.tryParse(_year.text.trim());
    try {
      widget.state.addSource(
        Citation(
          author: _author.text.trim(),
          title: _title.text.trim(),
          year: year,
          sourceType: _type.text.trim().isEmpty ? 'article' : _type.text.trim(),
          citationKey: _key.text.trim(),
        ),
        pdfPath: _pdfPath,
      );
      Navigator.of(context).pop();
    } on VaultRuleError catch (e) {
      setState(() => _error = e.message);
    } on FileSystemException catch (e) {
      setState(() => _error = 'Could not copy the PDF: ${e.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
      TextEditingController c,
      String label, {
      Key? key,
      ValueChanged<String>? onChanged,
      TextInputType? keyboard,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: key,
        controller: c,
        onChanged: onChanged,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label, isDense: true),
      ),
    );

    return AlertDialog(
      backgroundColor: Palette.paper,
      title: Text('Add reference note', style: TextStyles.pageTitle),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PdfRow(path: _pdfPath, onChoose: _choosePdf),
              const SizedBox(height: 16),
              field(_title, 'Title', key: const Key('source-title')),
              field(_author, 'Author', key: const Key('source-author')),
              Row(
                children: [
                  Expanded(
                    child: field(_year, 'Year', keyboard: TextInputType.number),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: field(_type, 'Type')),
                ],
              ),
              field(
                _key,
                'Citation key',
                onChanged: (_) => setState(() => _keyEdited = true),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(
                    color: Palette.danger,
                    fontSize: TextSize.ui,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: Palette.muted),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('source-save'),
          onPressed: _canSave ? _save : null,
          child: const Text('Add reference note'),
        ),
      ],
    );
  }
}

class _PdfRow extends StatelessWidget {
  const _PdfRow({required this.path, required this.onChoose});

  final String? path;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final p = path;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(Radii.medium),
        border: Border.all(color: Palette.line),
      ),
      child: Row(
        children: [
          Icon(
            Icons.picture_as_pdf_outlined,
            size: 20,
            color: p == null ? Palette.faint : Palette.accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              p == null ? 'No PDF chosen (optional)' : fileName(p),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: p == null ? TextStyles.body : null,
            ),
          ),
          TextButton(
            key: const Key('source-choose-pdf'),
            onPressed: onChoose,
            child: Text(p == null ? 'Choose PDF' : 'Change'),
          ),
        ],
      ),
    );
  }
}
