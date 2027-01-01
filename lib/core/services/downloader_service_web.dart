import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:web/web.dart' as web;

import 'downloader_service.dart';

class DownloaderServiceImpl implements DownloaderService {
  final log = Logger('DownloaderServiceWeb');

  @override
  Future<void> downloadFile({
    required Uint8List bytes,
    required String downloadName,
    String? mimeType,
  }) async {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType ?? 'application/octet-stream'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..style.display = 'none'
      ..download = downloadName;
    web.document.body!.append(anchor);
    try {
      anchor.click();
    } catch (e, s) {
      log.warning('Download blocked by browser: $e\n$s');
    } finally {
      anchor.remove();
      web.URL.revokeObjectURL(url);
    }
  }
}
