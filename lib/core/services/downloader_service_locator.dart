import 'downloader_service.dart';
import 'downloader_service_stub.dart'
    if (dart.library.js_interop) 'downloader_service_web.dart';

DownloaderService getDownloaderService() => DownloaderServiceImpl();
