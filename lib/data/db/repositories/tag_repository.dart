import '../database_helper.dart';
import '../models/tag.dart';

class TagRepository {
  TagRepository(this._databaseHelper);

  final DatabaseHelper _databaseHelper;

  Future<List<Tag>> getAllTags() async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      'tags',
      columns: <String>['id', 'name', 'is_default'],
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Tag.fromMap).toList();
  }

  Future<Tag> getOrCreateTag(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Tag name must not be blank.');
    }
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final existing = await txn.query(
        'tags',
        columns: <String>['id', 'name', 'is_default'],
        where: 'name = ? COLLATE NOCASE',
        whereArgs: <Object?>[trimmed],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return Tag.fromMap(existing.first);
      }
      final id = await txn.insert(
        'tags',
        <String, Object?>{
          'name': trimmed,
          'is_default': 0,
        },
      );
      return Tag(id: id, name: trimmed, isDefault: false);
    });
  }

  Future<void> renameTag(int id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
        newName,
        'newName',
        'Tag name must not be blank.',
      );
    }
    final db = await _databaseHelper.database;
    await db.update(
      'tags',
      <String, Object?>{'name': trimmed},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteTag(int id) async {
    final db = await _databaseHelper.database;
    await db.delete(
      'tags',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
