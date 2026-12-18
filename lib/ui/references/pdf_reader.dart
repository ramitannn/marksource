import 'dart:io';

import 'package:flutter/services.dart';
import 'package:marksource/app_state.dart';
import 'package:marksource/ui/theme/format.dart';
import 'package:marksource/ui/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

/// In-app PDF reader (pdfrx), shown over the content area. Scroll to read,
/// Ctrl+scroll or the buttons to zoom, Esc or the close button to return.
/// "PDF app" hands the file to the system viewer for printing or
/// annotating.
class PdfReader extends StatefulWidget {
  const PdfReader({super.key, required this.state, required this.path});

  final AppState state;
  final String path;

  @override
  State<PdfReader> createState() => _PdfReaderState();
}

class _PdfReaderState extends State<PdfReader> {
  final _controller = PdfViewerController();
  final _focus = FocusNode();
  int? _page;
  int? _pages;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _zoom(bool inwards) {
    if (!_controller.isReady) return;
    inwards ? _controller.zoomUp() : _controller.zoomDown();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final exists = File(widget.path).existsSync();
    final title = state.openPdfTitle?.trim().isNotEmpty == true
        ? state.openPdfTitle!
        : fileName(widget.path);
    final iconStyle = IconButton.styleFrom(
      foregroundColor: Palette.muted,
      visualDensity: VisualDensity.compact,
    );

    final bar = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Palette.rail,
        border: Border(bottom: BorderSide(color: Palette.line)),
      ),
      child: Row(
        children: [
          Icon(Icons.picture_as_pdf_outlined, size: 18, color: Palette.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              key: const Key('pdf-title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Palette.text,
                fontSize: TextSize.ui,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_pages != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'Page ${_page ?? 1} of $_pages',
                style: TextStyles.meta,
              ),
            ),
          IconButton(
            tooltip: 'Zoom out',
            style: iconStyle,
            onPressed: () => _zoom(false),
            icon: const Icon(Icons.zoom_out, size: 20),
          ),
          IconButton(
            tooltip: 'Zoom in',
            style: iconStyle,
            onPressed: () => _zoom(true),
            icon: const Icon(Icons.zoom_in, size: 20),
          ),
          if (state.files.canOpenExternally && exists)
            TextButton(
              key: const Key('pdf-system-app'),
              onPressed: () => state.files.open(widget.path),
              style: TextButton.styleFrom(foregroundColor: Palette.muted),
              child: const Text('PDF app'),
            ),
          IconButton(
            key: const Key('pdf-close'),
            tooltip: 'Close (Esc)',
            style: iconStyle,
            onPressed: state.closePdf,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );

    final body = exists
        ? PdfViewer.file(
            widget.path,
            controller: _controller,
            params: PdfViewerParams(
              backgroundColor: Palette.surface,
              // 2.x's margin: 16 set both the edges and the gap between pages.
              layoutStrategy: const SequentialPagesLayout(
                margin: 16,
                spacing: 16,
              ),
              onViewerReady: (document, controller) =>
                  setState(() => _pages = document.pages.length),
              onPageChanged: (page) => setState(() => _page = page),
              // Draggable scroll thumb on the right, showing the page.
              viewerOverlayBuilder: (context, size, handleLinkTap) => [
                PdfViewerScrollThumb(
                  controller: _controller,
                  orientation: ScrollbarOrientation.right,
                  thumbSize: const Size(44, 26),
                  thumbBuilder: (context, thumbSize, pageNumber, controller) =>
                      Container(
                        key: const Key('pdf-scroll-thumb'),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Palette.raised,
                          borderRadius: BorderRadius.circular(Radii.medium),
                          border: Border.all(color: Palette.line),
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 4),
                          ],
                        ),
                        child: Text(
                          pageNumber == null ? '' : '$pageNumber',
                          style: TextStyle(
                            color: Palette.text,
                            fontSize: TextSize.meta,
                          ),
                        ),
                      ),
                ),
              ],
              errorBannerBuilder: (context, error, stackTrace, ref) => Center(
                child: Text(
                  'This PDF could not be opened: $error',
                  style: TextStyles.body,
                ),
              ),
            ),
          )
        : Center(
            child: Text(
              'PDF not found: ${widget.path}',
              key: const Key('pdf-missing'),
              style: TextStyles.body,
            ),
          );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): state.closePdf,
      },
      child: Focus(
        focusNode: _focus,
        child: Material(
          key: const Key('pdf-reader'),
          color: Palette.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              bar,
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
