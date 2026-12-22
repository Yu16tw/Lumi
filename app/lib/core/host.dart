/// What differs between a phone app and the web version: where the database
/// lives, how files are handed over. Everything else is the same code.
library;

export 'host_io.dart' if (dart.library.js_interop) 'host_web.dart';
