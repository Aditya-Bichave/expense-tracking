import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

class FilePickerService {
  /// Lets the user choose where to store [bytes] and writes them there.
  ///
  /// Returns where the file went, for showing to the user, or null if they
  /// cancelled. Android hands out opaque content URIs, so there it is just the
  /// file name.
  Future<String?> saveFile({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final extensions = [fileName.split('.').last];
    final uri = await FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      darwinOptions: DarwinOptions(saveExtensions: extensions),
      windowsOptions: WindowsOptions(
        saveExtensions: extensions,
        lockParentWindow: true,
      ),
      linuxOptions: LinuxOptions(saveExtensions: extensions),
    );
    if (uri == null) return null;
    return uri.isScheme('file') ? uri.toFilePath() : fileName;
  }
}
