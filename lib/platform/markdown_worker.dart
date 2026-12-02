import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:marksource/core/markdown_export.dart';
import 'package:marksource/core/vault.dart';
import 'package:marksource/platform/markdown_mirror.dart';

/// Keeps a slipbox's Markdown copy (`Notes/`) in step on a background
/// isolate, so saving never waits for it. At 5,000 notes building and
/// checking the copy took about 300 ms a save on the UI thread.
///
/// It is handed the vault.json text just saved (no live objects cross over),
/// parses it, builds the export and writes it through its own
/// [MarkdownMirror], which remembers what it wrote, so unchanged files are
/// not rewritten. Exports asked for while one runs collapse into one, of the
/// latest text: a burst of changes costs one export, not one each.
class MarkdownWorker {
  /// Starts the isolate for the slipbox in [vaultDir]. Exports asked for
  /// before it is up wait for it.
  MarkdownWorker(String vaultDir, {required this.onResult}) {
    final replies = ReceivePort();
    _replies = replies;
    replies.listen(_onReply);
    Isolate.spawn(
      _main,
      (vaultDir, replies.sendPort),
      debugName: 'Markdown copy',
      errorsAreFatal: false,
    ).then(
      (isolate) => _isolate = isolate,
      onError: (Object e) {
        _failed = true;
        onResult(const [], 'Could not start the Markdown copy: $e');
      },
    );
  }

  /// Called after each export with the paths skipped (a file of the user's
  /// in the way) and an error message, if any.
  final void Function(List<String> skipped, String? error) onResult;

  late final ReceivePort _replies;
  Isolate? _isolate;
  SendPort? _send;
  bool _busy = false;
  bool _failed = false;
  bool _closing = false;
  String? _pending;
  final _idle = <Completer<void>>[];

  /// Exports the slipbox saved as [vaultJson] (soon, not now).
  void export(String vaultJson) {
    if (_failed || _closing) return;
    _pending = vaultJson;
    _pump();
  }

  /// Completes once nothing is waiting or running.
  Future<void> get idle {
    if (!_busy && _pending == null) return Future.value();
    final c = Completer<void>();
    _idle.add(c);
    return c.future;
  }

  void _pump() {
    final send = _send;
    if (send == null || _busy) return;
    final text = _pending;
    if (text == null) {
      for (final c in _idle) {
        c.complete();
      }
      _idle.clear();
      if (_closing) _shutDown();
      return;
    }
    _pending = null;
    _busy = true;
    send.send(text);
  }

  void _onReply(Object? message) {
    if (message is SendPort) {
      _send = message;
      _pump();
      return;
    }
    if (message is List && message.length == 2) {
      _busy = false;
      onResult([...(message[0] as List).cast<String>()], message[1] as String?);
      _pump();
    }
  }

  /// Finishes the export waiting, if any, then stops the isolate.
  void close() {
    _closing = true;
    if (_failed || (!_busy && _pending == null)) _shutDown();
  }

  void _shutDown() {
    _replies.close();
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _isolate = null;
  }

  static void _main((String, SendPort) args) {
    final (dir, reply) = args;
    final inbox = ReceivePort();
    reply.send(inbox.sendPort);
    final mirror = MarkdownMirror(Directory(dir));
    inbox.listen((message) {
      if (message is! String) return;
      try {
        final json = jsonDecode(message) as Map<String, Object?>;
        final skipped = mirror.write(buildMarkdownExport(Vault.fromJson(json)));
        reply.send([skipped, null]);
      } on FileSystemException catch (e) {
        reply.send([
          const <String>[],
          'The Markdown copy in $dir is not up to date: ${e.message}',
        ]);
      } on Object catch (e) {
        reply.send([const <String>[], 'The Markdown copy failed: $e']);
      }
    });
  }
}
