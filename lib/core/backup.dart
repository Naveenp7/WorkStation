import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'db.dart';
import 'settings.dart';

/// Builds / restores a single .zip that contains every record and media file.
class BackupService {
  static Future<Uint8List> buildZip(SettingsStore settings) async {
    final db = LocalDb.instance;
    final dump = await db.dump();
    final payload = {
      'app': 'workstation',
      'version': 1,
      'created': DateTime.now().toIso8601String(),
      'prefs': settings.exportPrefs(),
      'data': dump,
    };
    final archive = Archive();
    archive.addFile(ArchiveFile.string('data.json', jsonEncode(payload)));
    if (db.mediaDir.existsSync()) {
      for (final f in db.mediaDir.listSync().whereType<File>()) {
        final bytes = await f.readAsBytes();
        archive.addFile(ArchiveFile.bytes('media/${p.basename(f.path)}', bytes));
      }
    }
    return ZipEncoder().encodeBytes(archive);
  }

  static Future<File> writeTemp(Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().substring(0, 16).replaceAll(':', '-');
    final f = File(p.join(dir.path, 'workstation-backup-$stamp.zip'));
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  /// Returns number of restored records.
  static Future<int> restore(Uint8List zipBytes, SettingsStore settings) async {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    final dataFile = archive.files.where((f) => f.name == 'data.json').toList();
    if (dataFile.isEmpty) throw Exception('This is not a Workstation backup file.');
    final payload = jsonDecode(utf8.decode(dataFile.first.content)) as Map<String, dynamic>;
    if (payload['app'] != 'workstation') throw Exception('This is not a Workstation backup file.');
    final db = LocalDb.instance;
    final data = Map<String, dynamic>.from(payload['data'] as Map);
    await db.restore(data);
    for (final f in archive.files) {
      if (f.isFile && f.name.startsWith('media/')) {
        final out = File(p.join(db.mediaDir.path, p.basename(f.name)));
        await out.writeAsBytes(f.content, flush: true);
      }
    }
    if (payload['prefs'] is Map) await settings.importPrefs(Map<String, dynamic>.from(payload['prefs']));
    return data.values.fold<int>(0, (a, b) => a + (b as List).length);
  }
}
