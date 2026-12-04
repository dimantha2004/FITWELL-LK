import 'dart:convert';

import '../local/database.dart';
import '../remote/api_client.dart';
import '../repositories/synced_repository.dart';

class SyncReport {
  const SyncReport({this.pushed = 0, this.conflicts = 0, this.failed = 0});
  final int pushed;
  final int conflicts;
  final int failed;
}

/// Pushes the outbox (409: server wins, other 4xx: marked failed, offline/5xx/401: stop),
/// then pulls and merges every collection.
class SyncEngine {
  SyncEngine(this.db, this.api, List<SyncHandler> handlers)
      : _handlers = {for (final h in handlers) h.resource: h};

  final AppDatabase db;
  final ApiClient api;
  final Map<String, SyncHandler> _handlers;

  Future<SyncReport> run() async {
    final report = await push();
    for (final h in _handlers.values) {
      await h.pull(api);
    }
    return report;
  }

  Future<SyncReport> push() async {
    var pushed = 0, conflicts = 0, failed = 0;
    for (final op in await db.sendableOps()) {
      final handler = _handlers[op.resource];
      if (handler == null) {
        await db.removeOp(op.id);
        continue;
      }
      try {
        final result = await _send(op);
        await db.removeOp(op.id);
        // Only overwrite the local row if the user has not edited it again meanwhile.
        if (result is Map<String, dynamic> && !await db.hasPending(op.resource, op.recordId)) {
          await handler.applyServerRecord(result);
        }
        pushed++;
      } on ApiException catch (e) {
        // Known limit: an operation that always gets a 5xx blocks the queue behind it.
        if (e.isTransient || e.kind == ApiErrorKind.unauthorized) rethrow;
        if (e.kind == ApiErrorKind.conflict && e.current != null) {
          await db.removeOp(op.id);
          if (!await db.hasPending(op.resource, op.recordId)) await handler.applyServerRecord(e.current!);
          conflicts++;
        } else {
          // Validation errors etc. will not fix themselves by retrying.
          await db.markOpFailed(op, e.message);
          failed++;
        }
      }
    }
    return SyncReport(pushed: pushed, conflicts: conflicts, failed: failed);
  }

  Future<dynamic> _send(PendingOp op) {
    final body = op.payload == null ? null : jsonDecode(op.payload!);
    final path = '${op.resource}/${op.recordId}';
    return switch (op.operation) {
      'create' => api.post(op.resource, body),
      'update' => api.put(path, body),
      'delete' => api.delete(path),
      _ => throw ArgumentError('Unknown operation ${op.operation}'),
    };
  }
}
