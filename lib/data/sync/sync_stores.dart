/// The local Sembast stores the sync service knows about.
///
/// Each one has a matching Cloudflare sync table (`/api/sync/{name}`) with the same name. Every save or
/// delete made through a repository also writes an entry in [outboxStore],
/// so the sync service knows what to upload next.
library;

import 'package:sembast/sembast.dart';

/// The record stores that sync, by name. Local store name == Cloudflare sync table.
const syncedStoreNames = ['shows', 'gear', 'saved_mixes', 'tours'];

StoreRef<String, Map<String, Object?>> recordStore(String name) =>
    stringMapStoreFactory.store(name);

/// Key `shows/ID` → `{store: shows, id: ID, updatedAt: ...}`.
final outboxStore = stringMapStoreFactory.store('sync_outbox');

/// Small key/value facts about syncing: who owns the local copy, and how far
/// each table has been pulled.
final syncMetaStore = StoreRef<String, Object?>('sync_meta');

const ownerKey = 'owner';

/// Each table's pull bookmark. "pull2/" since Genres: the server never sent
/// older builds anything but Runs, so the first sync after updating starts
/// over and pulls the whole Setlist once. Rows already here are skipped
/// (they aren't newer), so the re-pull changes nothing that's already right.
String pullCursorKey(String table) => 'pull2/$table';

String outboxKey(String store, String id) => '$store/$id';

/// Queues a record for upload. Call inside the same transaction as the write.
Future<void> enqueue(
  DatabaseClient txn,
  String store,
  String id,
  String updatedAt,
) => outboxStore.record(outboxKey(store, id)).put(txn, {
  'store': store,
  'id': id,
  'updatedAt': updatedAt,
});
