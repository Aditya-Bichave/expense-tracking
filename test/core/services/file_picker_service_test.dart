import 'dart:typed_data';

import 'package:expense_tracker/core/services/file_picker_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePicker extends FilePickerPlatform {
  Uri? answer;
  String? fileName;
  Uint8List? bytes;
  String? mimeType;
  WindowsOptions? windowsOptions;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    this.fileName = fileName;
    this.bytes = bytes;
    this.mimeType = mimeType;
    this.windowsOptions = windowsOptions;
    return answer;
  }
}

void main() {
  late _FakePicker picker;

  setUp(() => FilePickerPlatform.instance = picker = _FakePicker());

  Future<String?> save() => FilePickerService().saveFile(
    dialogTitle: 'Save',
    fileName: 'report.csv',
    bytes: Uint8List.fromList([1, 2]),
    mimeType: 'text/csv',
  );

  test('hands over the content and returns the chosen path', () async {
    final target = Uri.file('/home/me/report.csv');
    picker.answer = target;

    expect(await save(), target.toFilePath());
    expect(picker.fileName, 'report.csv');
    expect(picker.bytes, [1, 2]);
    expect(picker.mimeType, 'text/csv');
    expect(picker.windowsOptions?.saveExtensions, ['csv']);
  });

  test('shows the file name when the location is not a path', () async {
    picker.answer = Uri.parse('content://downloads/42');

    expect(await save(), 'report.csv');
  });

  test('returns null when cancelled', () async {
    expect(await save(), isNull);
  });
}
