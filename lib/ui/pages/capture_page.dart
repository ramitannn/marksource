import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zettel_app/app_state.dart';
import 'package:zettel_app/ui/theme.dart';
import 'package:zettel_app/ui/widgets/page_parts.dart';

class CapturePage extends StatefulWidget {
  const CapturePage({super.key, required this.state});

  final AppState state;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String? _status;

  void _save() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    widget.state.vault.capture(text);
    _controller.clear();
    setState(
      () =>
          _status = 'Captured. ${widget.state.vault.inbox().length} in inbox.',
    );
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageHeader(
          title: 'Capture',
          subtitle: 'Write it down now. Sort it in the inbox later.',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.enter, control: true):
                    _save,
              },
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                minLines: 8,
                maxLines: 16,
                style: TextStyles.reading,
                decoration: const InputDecoration(
                  hintText: 'A thought, a quote, a question',
                  contentPadding: EdgeInsets.all(18),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          // Wrap, not Row: this page shrinks to list width when a note is open.
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                onPressed: _save,
                child: const Text('Save to inbox'),
              ),
              const Text('Ctrl+Enter', style: TextStyles.meta),
              if (_status != null) Text(_status!, style: TextStyles.body),
            ],
          ),
        ),
      ],
    );
  }
}
