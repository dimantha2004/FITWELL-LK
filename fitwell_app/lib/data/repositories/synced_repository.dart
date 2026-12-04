import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../local/database.dart';
import '../remote/api_client.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// What the sync engine needs from each kind of record.
abstract class SyncHandler {
  /// API collection name, e.g. "plans" -> /api/plans
  String get resource;

  /// Store a record returned by the server as the synced local copy.
  Future<void> applyServerRecord(Map<String, dynamic> json);

  /// Download the server state and merge it into the local database.
  Future<void> pull(ApiClient api);
}

/// Offline-first base: each write goes to SQLite and the outbox in one transaction.
abstract class SyncedRepository<T extends Table, D extends Insertable<D>> implements SyncHandler {
  SyncedRepository(this.db, this.onLocalChange);

  final AppDatabase db;
  final void Function() onLocalChange;

  TableInfo<T, D> get table;
  String idOf(D row);
  Map<String, dynamic> toJson(D row);

  /// Builds a local row from server JSON, marked as synced.
  Insertable<D> fromJson(Map<String, dynamic> json);

  GeneratedColumn<String> get _id => table.columnsByName['id']! as GeneratedColumn<String>;

  /// Replaces the whole row (a drift upsert would skip cleared fields) and queues it.
  Future<void> save(D row, {required bool isNew}) async {
    await db.transaction(() async {
      await db.into(table).insert(row, mode: InsertMode.insertOrReplace);
      await db.enqueue(resource, idOf(row), isNew ? 'create' : 'update', toJson(row));
    });
    onLocalChange();
  }

  Future<void> delete(String id) async {
    await db.transaction(() async {
      await (db.delete(table)..where((_) => _id.equals(id))).go();
      await db.enqueue(resource, id, 'delete', null);
    });
    onLocalChange();
  }

  @override
  Future<void> applyServerRecord(Map<String, dynamic> json) =>
      db.into(table).insert(fromJson(json), mode: InsertMode.insertOrReplace);

  @override
  Future<void> pull(ApiClient api) async {
    final list = (await api.get(resource) as List).cast<Map<String, dynamic>>();
    await merge(list);
  }

  /// Rows with unsent changes are kept, other server rows overwrite the local copy,
  /// and synced local rows the server no longer has are deleted.
  Future<void> merge(List<Map<String, dynamic>> serverRows) => db.transaction(() async {
        final pending = await db.pendingIds(resource);
        final serverIds = <String>{};
        for (final json in serverRows) {
          final id = json['id'] as String;
          serverIds.add(id);
          if (!pending.contains(id)) await applyServerRecord(json);
        }
        await (db.delete(table)..where((_) => _id.isNotIn({...serverIds, ...pending}))).go();
      });
}

DateTime parseInstant(Object? v) => DateTime.parse(v as String).toUtc();

String instant(DateTime d) => d.toUtc().toIso8601String();

/// yyyy-MM-dd for LocalDate fields (wellness date, goal dates).
String localDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseLocalDate(Object? v) => DateTime.parse(v as String);
