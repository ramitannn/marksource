import 'dart:io';

import 'package:file_selector/file_selector.dart';

/// File system actions the UI needs, behind an interface so widget tests can
/// swap in a fake (native pickers cannot run in tests).
abstract interface class FileActions {
  /// Opens the system file picker for one PDF. Null if cancelled.
  Future<String?> pickPdf();

  /// Opens the system file picker for one image. Null if cancelled.
  Future<String?> pickImage();

  /// Opens the system folder picker. Null if cancelled.
  Future<String?> pickFolder();

  /// Picks an image, PDF or video to attach to an AI vault entry.
  Future<String?> pickAttachment();

  /// Opens [path] in the system's default app.
  Future<void> open(String path);

  /// Shows [path] in the system file manager, selected where the OS can.
  Future<void> reveal(String path);

  bool exists(String path);

  /// False where the OS gives no way to hand a file to another app (iOS).
  bool get canOpenExternally;
}

class SystemFileActions implements FileActions {
  const SystemFileActions();

  static const _pdf = XTypeGroup(
    label: 'PDF',
    extensions: ['pdf'],
    mimeTypes: ['application/pdf'],
    uniformTypeIdentifiers: ['com.adobe.pdf'],
  );

  @override
  Future<String?> pickPdf() async {
    final file = await openFile(acceptedTypeGroups: const [_pdf]);
    return file?.path;
  }

  static const _image = XTypeGroup(
    label: 'Images',
    extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'svg'],
    mimeTypes: ['image/*'],
    uniformTypeIdentifiers: ['public.image'],
  );

  @override
  Future<String?> pickImage() async {
    final file = await openFile(acceptedTypeGroups: const [_image]);
    return file?.path;
  }

  static const _attachment = XTypeGroup(
    label: 'Images, PDFs and videos',
    extensions: [
      'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'pdf', //
      'mp4', 'mov', 'mkv', 'webm', 'avi', 'm4v',
    ],
  );

  @override
  Future<String?> pickAttachment() async {
    final file = await openFile(acceptedTypeGroups: const [_attachment]);
    return file?.path;
  }

  @override
  Future<String?> pickFolder() =>
      getDirectoryPath(confirmButtonText: 'Use this folder');

  @override
  Future<void> open(String path) async {
    if (Platform.isWindows) {
      await Process.run('explorer.exe', [path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [path]);
    }
  }

  @override
  Future<void> reveal(String path) async {
    if (Platform.isWindows) {
      // "/select," then the path as its own argument: Explorer opens the
      // folder with the file highlighted.
      await Process.run('explorer.exe', ['/select,', path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', ['-R', path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [File(path).parent.path]);
    }
  }

  @override
  bool exists(String path) => File(path).existsSync();

  @override
  bool get canOpenExternally =>
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;
}
