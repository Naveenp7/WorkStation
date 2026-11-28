import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Local-first document store backed by SQLite.
/// Every record lives in the `docs` table, grouped by collection.
class LocalDb {
  LocalDb._();
  static final LocalDb instance = LocalDb._();

  Database? _db;
  late Directory mediaDir;

  Database get db => _db!;

  Future<void> open() async {
    final dir = await getApplicationDocumentsDirectory();
    mediaDir = Directory(p.join(dir.path, 'media'));
    if (!mediaDir.existsSync()) mediaDir.createSync(recursive: true);
    _db = await openDatabase(
      p.join(dir.path, 'workstation.db'),
      version: 1,
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE docs(
            collection TEXT NOT NULL,
            id TEXT NOT NULL,
            data TEXT NOT NULL,
            updated INTEGER NOT NULL,
            PRIMARY KEY(collection, id)
          )''');
        await db.execute('CREATE INDEX idx_docs_col ON docs(collection)');
      },
    );
  }

  String get dbPath => _db!.path;

  Future<List<Map<String, dynamic>>> all(String collection) async {
    final rows = await db.query('docs',
        where: 'collection = ?', whereArgs: [collection], orderBy: 'updated DESC');
    return rows
        .map((r) => jsonDecode(r['data'] as String) as Map<String, dynamic>)
        .toList();
  }

  Future<void> put(String collection, String id, Map<String, dynamic> data) async {
    await db.insert(
      'docs',
      {
        'collection': collection,
        'id': id,
        'data': jsonEncode(data),
        'updated': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> remove(String collection, String id) async {
    await db.delete('docs', where: 'collection = ? AND id = ?', whereArgs: [collection, id]);
  }

  Future<void> clearCollection(String collection) async {
    await db.delete('docs', where: 'collection = ?', whereArgs: [collection]);
  }

  /// Full dump of every collection, used for backup.
  Future<Map<String, List<Map<String, dynamic>>>> dump() async {
    final rows = await db.query('docs');
    final out = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      out.putIfAbsent(r['collection'] as String, () => []).add(
          jsonDecode(r['data'] as String) as Map<String, dynamic>);
    }
    return out;
  }

  Future<void> restore(Map<String, dynamic> data) async {
    await db.transaction((txn) async {
      await txn.delete('docs');
      for (final entry in data.entries) {
        for (final item in (entry.value as List)) {
          final m = Map<String, dynamic>.from(item as Map);
          await txn.insert('docs', {
            'collection': entry.key,
            'id': m['id'] as String,
            'data': jsonEncode(m),
            'updated': DateTime.now().millisecondsSinceEpoch,
          });
        }
      }
    });
  }

  Future<void> wipe() async {
    await db.delete('docs');
    if (mediaDir.existsSync()) {
      for (final f in mediaDir.listSync()) {
        try {
          f.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Copies bytes into the private media folder and returns the absolute path.
  Future<String> saveMedia(List<int> bytes, String extension) async {
    final name = '${DateTime.now().microsecondsSinceEpoch}.$extension';
    final file = File(p.join(mediaDir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Stored paths are absolute; after restore on a new install the app dir
  /// may differ, so resolve by file name inside the media folder.
  String resolveMedia(String storedPath) {
    final f = File(storedPath);
    if (f.existsSync()) return storedPath;
    return p.join(mediaDir.path, p.basename(storedPath));
  }
}
