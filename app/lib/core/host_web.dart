import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:web/web.dart' as web;

import 'db.dart';
import 'undo_store.dart';

/// Web: the same SQLite, compiled to WebAssembly; the browser keeps the file in
/// IndexedDB. The same migrations run, and a copy is put aside before each one.
const bool kWebApp = true;

typedef HostStorage = ({DatabaseFactory factory, String dbPath, String dbBackups, String snapshots, CopyAside copyAside, bool shared});

/// Each tab keeps the whole database in its own memory and writes it back, so
/// only one tab may have it. The lock lasts as long as the page. Browsers from
/// before Web Locks (Safari 15.4) go on without it.
Future<bool> hostLock() {
  if (!(web.window.navigator as JSObject).has('locks')) return Future.value(true);
  final got = Completer<bool>();
  JSPromise<JSAny?> hold(web.Lock? lock) {
    if (!got.isCompleted) got.complete(lock != null);
    // a promise that never ends keeps the lock
    return (lock == null ? Future<JSAny?>.value() : Completer<JSAny?>().future).toJS;
  }

  web.window.navigator.locks.request('lumi-data', web.LockOptions(ifAvailable: true), hold.toJS);
  return got.future;
}

/// Pages published before the lock existed do not know it and may still be open.
/// They keep writing [kDbFile]; from 1.4.0 on the data lives under a new name,
/// which they never touch. The old file is copied once and then left alone.
const _dbFile = 'lumi-2.db', _copied = 'lumi-2.copied';

Future<void> _moveOnce(DatabaseFactory f) async {
  if (await f.databaseExists(_copied) || !await f.databaseExists(kDbFile)) return;
  for (final ext in ['', '-journal']) {
    if (await f.databaseExists('$kDbFile$ext')) await f.writeDatabaseBytes('$_dbFile$ext', await f.readDatabaseBytes('$kDbFile$ext'));
  }
  final db = await f.openDatabase(_dbFile);
  final ok = await db.rawQuery('PRAGMA quick_check');
  await db.close();
  if (ok.length != 1 || ok.single.values.single != 'ok') {
    throw StateError('舊資料複製得不完整。請關掉其他 LUMI 分頁，再重新整理。');
  }
  await f.writeDatabaseBytes(_copied, Uint8List.fromList([1]));
}

Future<HostStorage> hostStorage() async {
  // a shared worker needs Safari 16; the plain worker runs everywhere
  final f = databaseFactoryFfiWebBasicWebWorker;
  await _moveOnce(f);
  return (factory: f, dbPath: _dbFile, dbBackups: 'backup', snapshots: '', copyAside: _copyAside, shared: true);
}

/// Browsers have no folders: a spare copy per upgrade step is kept under another name.
Future<String> _copyAside(String path, String dir, String tag) async {
  final f = databaseFactoryFfiWebBasicWebWorker;
  final dest = '$dir-$tag-$path';
  await f.writeDatabaseBytes(dest, await f.readDatabaseBytes(path));
  return dest;
}

/// The browser keeps the copies from before an import as two more files next to
/// the database: the newest, and the one before it.
class _WebUndoStore implements UndoStore {
  static const _now = 'lumi-before-import.json', _old = 'lumi-before-import-older.json';
  DatabaseFactory get _f => databaseFactoryFfiWebBasicWebWorker;

  Future<Uint8List?> _bytes(String name) async => await _f.databaseExists(name) ? _f.readDatabaseBytes(name) : null;

  @override
  Future<String?> read() async {
    final b = await _bytes(_now);
    return b == null || b.isEmpty ? null : utf8.decode(b);
  }

  @override
  Future<void> write(String json) async {
    final before = await _bytes(_now);
    if (before != null) await _f.writeDatabaseBytes(_old, before);
    final bytes = utf8.encode(json);
    await _f.writeDatabaseBytes(_now, bytes);
    if ((await _bytes(_now))?.length != bytes.length) throw StateError('copy not kept');
  }

  @override
  Future<void> discard() async => _f.writeDatabaseBytes(_now, await _bytes(_old) ?? Uint8List(0));
}

UndoStore hostUndoStore(String snapshots) => _WebUndoStore();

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
Future<bool> hostSaveText(String name, String content, {String mime = 'application/json'}) async {
  final f = web.File([content.toJS].toJS, name, web.FilePropertyBag(type: mime));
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
