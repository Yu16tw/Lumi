import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'backup.dart';
import 'backup_code.dart';

/// Optional password protection for an exported backup, built only from the
/// primitives of `package:crypto`:
///
///  * PBKDF2-HMAC-SHA256 (random 16-byte salt) stretches the password,
///  * two keys are derived from the result, one to hide and one to check,
///  * the gzipped JSON is XORed with HMAC-SHA256 in counter mode (random
///    16-byte nonce),
///  * HMAC-SHA256 over every part of the file is checked before anything is
///    unpacked (encrypt-then-MAC).
///
/// The password is never stored; a lost password cannot be recovered.
const kEncryptedFormat = 'lumi-backup-enc';

/// Stored in each file, so it can be raised later.
const kKdfIterations = 120000;
const _maxIterations = 1000000;
const kMinPassword = 6;

const _wrong = '密碼不對，或檔案被改過。手機裡的資料完全沒有動。';

/// Whether [text] is a backup that needs a password.
bool isEncryptedBackup(String text) {
  var t = text.trimLeft();
  if (t.startsWith('\uFEFF')) t = t.substring(1);
  // the format name is written first
  return t.startsWith('{"format":"$kEncryptedFormat"');
}

Uint8List _random(int n) {
  final r = math.Random.secure();
  return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
}

List<int> _hmac(List<int> key, List<int> data) => Hmac(sha256, key).convert(data).bytes;

/// One 32-byte block of PBKDF2, pausing now and then so the screen stays alive.
Future<List<int>> pbkdf2(String password, List<int> salt, int iterations) async {
  final prf = Hmac(sha256, utf8.encode(password));
  var u = prf.convert([...salt, 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(u);
  for (var i = 1; i < iterations; i++) {
    u = prf.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
    if (i % 5000 == 0) await Future<void>.delayed(Duration.zero);
  }
  return out;
}

Uint8List _xorStream(List<int> key, List<int> nonce, List<int> data) {
  final prf = Hmac(sha256, key);
  final out = Uint8List(data.length);
  final block = Uint8List(nonce.length + 4)..setAll(0, nonce);
  final counter = ByteData.sublistView(block, nonce.length);
  for (var i = 0, n = 0; i < data.length; n++) {
    counter.setUint32(0, n);
    final pad = prf.convert(block).bytes;
    for (var j = 0; j < pad.length && i < data.length; j++, i++) {
      out[i] = data[i] ^ pad[j];
    }
  }
  return out;
}

List<int> _tag(List<int> macKey, int iterations, List<int> salt, List<int> nonce, List<int> body) =>
    _hmac(macKey, [...utf8.encode('$kEncryptedFormat|1|$iterations|'), ...salt, ...nonce, ...body]);

/// The text of an encrypted backup file holding [json].
Future<String> encryptBackup(String json, String password, {int iterations = kKdfIterations}) async {
  final salt = _random(16), nonce = _random(16);
  final master = await pbkdf2(password, salt, iterations);
  final packed = GZipEncoder().encodeBytes(utf8.encode(json));
  final body = _xorStream(_hmac(master, utf8.encode('enc')), nonce, packed);
  return jsonEncode({
    'format': kEncryptedFormat,
    'v': 1,
    'iterations': iterations,
    'salt': base64.encode(salt),
    'nonce': base64.encode(nonce),
    'mac': base64.encode(_tag(_hmac(master, utf8.encode('mac')), iterations, salt, nonce, body)),
    'data': base64.encode(body),
  });
}

/// The plain JSON inside, or a [BackupError]; nothing is stored either way.
Future<String> decryptBackup(String text, String password) async {
  if (text.length > kMaxBackupChars) throw BackupError('這段內容太大了，不像是 LUMI 的備份');
  var t = text.trim();
  if (t.startsWith('\uFEFF')) t = t.substring(1);
  final int iterations;
  final List<int> salt, nonce, mac, body;
  try {
    final m = jsonDecode(t) as Map<String, dynamic>;
    if (m['v'] != 1) throw BackupError('這份備份來自較新版本的 LUMI，請先更新 App 再匯入');
    iterations = m['iterations'] as int;
    salt = base64.decode(m['salt'] as String);
    nonce = base64.decode(m['nonce'] as String);
    mac = base64.decode(m['mac'] as String);
    body = base64.decode(m['data'] as String);
  } on BackupError {
    rethrow;
  } catch (_) {
    throw BackupError('備份內容不完整或損壞了（手機裡的資料沒有動）');
  }
  if (iterations < 1 || iterations > _maxIterations || mac.length != 32) throw BackupError(_wrong);
  final master = await pbkdf2(password, salt, iterations);
  final want = _tag(_hmac(master, utf8.encode('mac')), iterations, salt, nonce, body);
  var diff = 0;
  for (var i = 0; i < want.length; i++) {
    diff |= want[i] ^ mac[i];
  }
  if (diff != 0) throw BackupError(_wrong);
  try {
    final packed = _xorStream(_hmac(master, utf8.encode('enc')), nonce, body);
    return utf8.decode(const GZipDecoder().decodeBytes(packed, verify: true, maxOutputSize: kMaxUnpackedBytes));
  } catch (_) {
    throw BackupError('備份內容不完整或損壞了（手機裡的資料沒有動）');
  }
}
