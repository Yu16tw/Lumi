import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'backup.dart';
import 'db.dart';
import 'undo_store.dart';

/// Phone: SQLite file in the app's private storage.
const bool kWebApp = false;

typedef HostStorage = ({DatabaseFactory factory, String dbPath, String dbBackups, String snapshots, CopyAside copyAside, bool shared});

Future<HostStorage> hostStorage() async {
  final support = (await getApplicationSupportDirectory()).path;
  return (
    factory: databaseFactory,
    dbPath: p.join(await getDatabasesPath(), kDbFile),
    dbBackups: p.join(support, 'db_backups'),
    snapshots: p.join(support, 'backups'),
    copyAside: backupDbFile,
    shared: false,
  );
}

const _backup = MethodChannel('lumi/backup');
Future<bool> hostSaveText(String name, String content, {String mime = 'application/json'}) async =>
    await _backup.invokeMethod<bool>('export', {'name': name, 'content': content, 'mime': mime}) ?? false;
Future<String?> hostOpenText() => _backup.invokeMethod<String>('import');

/// The gallery and the share sheet. No storage permission: MediaStore on
/// Android 10 and newer, the document picker before that.
const _photo = MethodChannel('lumi/photo');
Future<bool> hostSavePhoto(Uint8List png, String name) async => await _photo.invokeMethod<bool>('save', {'name': name, 'bytes': png}) ?? false;
Future<bool> hostSharePhoto(Uint8List png, String name) async => await _photo.invokeMethod<bool>('share', {'name': name, 'bytes': png}) ?? false;

UndoStore hostUndoStore(String snapshots) => FileUndoStore(snapshots);

/// A phone runs one copy of the app.
Future<bool> hostLock() async => true;

/// Only browsers have to ask for this.
Future<bool> hostKeepStorage() async => true;
