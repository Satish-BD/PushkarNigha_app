export 'external_launcher_stub.dart'
    if (dart.library.io) 'external_launcher_io.dart'
    if (dart.library.js_interop) 'external_launcher_web.dart';
