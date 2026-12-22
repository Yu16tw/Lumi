import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:web/web.dart' as web;

import 'db.dart';

/// Web: the same SQLite, compiled to WebAssembly; the browser keeps the file in
/// IndexedDB. The same migrations run, and a copy is put aside before each one.
const bool kWebApp = true;

typedef HostStorage = ({DatabaseFactory factory, String dbPath, String dbBackups, String snapshots, CopyAside copyAside, bool shared});

Future<HostStorage> hostStorage() async => (
  // a shared worker needs Safari 16; the plain worker runs everywhere
  factory: databaseFactoryFfiWebBasicWebWorker,
  dbPath: kDbFile,
  dbBackups: 'backup',
  snapshots: '',
  copyAside: _copyAside,
  shared: true,
);

/// Browsers have no folders: one spare copy under another name is kept.
Future<String> _copyAside(String path, String dir, String tag) async {
  final f = databaseFactoryFfiWebBasicWebWorker;
  final dest = '$dir-$path';
  await f.writeDatabaseBytes(dest, await f.readDatabaseBytes(path));
  return dest;
}

web.File _file(Uint8List bytes, String name, String type) => web.File([bytes.toJS].toJS, name, web.FilePropertyBag(type: type));

Future<bool> _download(web.File f) async {
  final url = web.URL.createObjectURL(f);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = f.name;
  web.document.body!.append(a);
  a
    ..click()
    ..remove();
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
  return true;
}

/// iPhone: the share sheet, which also offers "save image". False when the
/// browser can not share files or the user closed the sheet.
Future<bool?> _share(web.File f) async {
  final d = web.ShareData(files: [f].toJS);
  try {
    if (!web.window.navigator.canShare(d)) return null;
    await web.window.navigator.share(d).toDart;
    return true;
  } catch (e) {
    return '$e'.contains('AbortError') ? false : null;
  }
}

/// Opened from the home screen: Safari's download page is missing there, so the
/// share sheet with "save to Files" is used. In a browser tab a download is best.
Future<bool> hostSaveText(String name, String content) async {
  final f = web.File([content.toJS].toJS, name, web.FilePropertyBag(type: 'application/json'));
  final homeScreen = web.window.matchMedia('(display-mode: standalone)').matches;
  return (homeScreen ? await _share(f) : null) ?? await _download(f);
}

Future<String?> hostOpenText() {
  final done = Completer<String?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.json,application/json,text/plain'
    ..style.display = 'none';
  // Safari forgets a file field that is not part of the page
  web.document.body!.append(input);
  void finish(String? s) {
    input.remove();
    if (!done.isCompleted) done.complete(s);
  }

  input.onchange = (web.Event _) {
    final f = input.files?.item(0);
    if (f == null) return finish(null);
    f.text().toDart.then((t) => finish(t.toDart), onError: (_) => finish(null));
  }.toJS;
  input.oncancel = (web.Event _) {
    finish(null);
  }.toJS;
  input.click();
  return done.future;
}

Future<bool> hostSavePhoto(Uint8List png, String name) async {
  final f = _file(png, name, 'image/png');
  return await _share(f) ?? await _download(f);
}

Future<bool> hostSharePhoto(Uint8List png, String name) => hostSavePhoto(png, name);

/// Asks the browser not to throw the data away when space gets tight.
Future<bool> hostKeepStorage() async {
  try {
    return (await web.window.navigator.storage.persist().toDart).toDart;
  } catch (_) {
    return false;
  }
}
