import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Quick capture: a small box over whatever screen is open. Enter saves to
/// the inbox and clears the box for the next thought; Esc closes. For
/// figures, PDFs or keywords, "More options" moves the text to Capture.
class QuickCapture extends StatefulWidget {
  const QuickCapture({super.key, required this.state});

  final AppState state;

  @override
  State<QuickCapture> createState() => _QuickCaptureState();
}

class _QuickCaptureState extends State<QuickCapture> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  String? _status;

  @override
  void initState() {
    super.initState();
    // autofocus is not enough: it yields when another field (the Capture
    // page's text box) already has focus, and then Esc would not reach us.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final note = widget.state.captureNote(_text.text);
    if (note == null) return;
    _text.clear();
    setState(
      () => _status = 'Saved. ${widget.state.vault.inbox().length} in inbox.',
    );
  }

  /// Carries the typed text over to the Capture page.
  void _more() {
    final state = widget.state;
    final typed = _text.text.trim();
    if (typed.isNotEmpty) {
      state.captureDraft = state.captureDraft.trim().isEmpty
          ? typed
          : '${state.captureDraft.trimRight()}\n\n$typed';
    }
    state
      ..closeQuickCapture()
      ..select(Section.capture);
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape):
            widget.state.closeQuickCapture,
      },
      child: Material(
        key: const Key('quick-capture'),
        color: Palette.paper,
        elevation: 12,
        shadowColor: Colors.black,
        borderRadius: BorderRadius.circular(Radii.large),
        child: Container(
          width: 560,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.large),
            border: Border.all(color: Palette.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.bolt, size: 18, color: Palette.accent),
                  SizedBox(width: 6),
                  Text('Quick capture', style: TextStyles.groupLabel),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('quick-capture-input'),
                controller: _text,
                focusNode: _focus,
                minLines: 1,
                maxLines: 4,
                // Enter saves; the box wraps long thoughts but stays quick.
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                style: TextStyles.reading,
                decoration: const InputDecoration(
                  hintText: 'A thought, a quote, a question',
                  contentPadding: EdgeInsets.all(14),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _status ?? 'Enter saves to the inbox. Esc closes.',
                      key: const Key('quick-capture-status'),
                      style: TextStyles.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    key: const Key('quick-capture-more'),
                    onPressed: _more,
                    style: TextButton.styleFrom(
                      foregroundColor: Palette.muted,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('More options'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
