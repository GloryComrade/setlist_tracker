// Genres (build 7) must not lose anything a runner saved before it.
//
// test/fixtures/build6_records.json was written by build 6's own code
// (commit 1d15bb4): Shows of every shape it saved (plain, Studio Tracks,
// Saved Mix + song clip, incline only, weather, Go Live GPS route, Health
// import, Opening Night kept off the Crew, deleted), Gear, a Saved Mix and
// two running Tours. Every test here reads those exact records with the new
// code.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:setlist_tracker/data/local/sembast_repositories.dart';
import 'package:setlist_tracker/data/sync/remote_store.dart';
import 'package:setlist_tracker/data/sync/sync_engine.dart';
import 'package:setlist_tracker/data/sync/sync_stores.dart';
import 'package:setlist_tracker/models/entity.dart';
import 'package:setlist_tracker/models/gear.dart';
import 'package:setlist_tracker/models/saved_mix.dart';
import 'package:setlist_tracker/models/show.dart';
import 'package:setlist_tracker/models/sport.dart';
import 'package:setlist_tracker/models/tour.dart';

import 'fakes/fake_backend.dart';

final Map<String, List<Map<String, Object?>>> build6 = () {
  final raw = jsonDecode(
    File('test/fixtures/build6_records.json').readAsStringSync(),
  ) as Map<String, Object?>;
  return {
    for (final e in raw.entries)
      e.key: [
        for (final r in e.value as List) Map<String, Object?>.from(r as Map),
      ],
  };
}();

/// The models that read each synced table.
final Map<String, Entity Function(Map<String, Object?>)> readers = {
  'shows': Show.fromJson,
  'gear': Gear.fromJson,
  'saved_mixes': SavedMix.fromJson,
  'tours': Tour.fromJson,
};

/// Keys build 7 may add when it saves an old record again. Every other key
/// must come back with exactly the value build 6 wrote.
const addedKeys = {'sport', 'sportName', 'extras', 'sports', 'event'};

/// [after] holds every key of [before] with the same value (deeply), except
/// schemaVersion, which build 7 bumps when it saves.
void expectKeeps(
  Map<String, Object?> before,
  Map<String, Object?> after,
  String where,
) {
  for (final e in before.entries) {
    if (e.key == 'schemaVersion') continue;
    expect(after.containsKey(e.key), isTrue, reason: '$where lost ${e.key}');
    final a = jsonDecode(jsonEncode(after[e.key]));
    final b = jsonDecode(jsonEncode(e.value));
    if (a is Map && b is Map) {
      expectKeeps(
        Map<String, Object?>.from(b),
        Map<String, Object?>.from(a),
        '$where.${e.key}',
      );
    } else if (a is List && b is List && a.isNotEmpty && a.first is Map) {
      expect(a.length, b.length, reason: '$where.${e.key} length');
      for (var i = 0; i < a.length; i++) {
        expectKeeps(
          Map<String, Object?>.from(b[i] as Map),
          Map<String, Object?>.from(a[i] as Map),
          '$where.${e.key}[$i]',
        );
      }
    } else {
      expect(a, b, reason: '$where.${e.key} changed');
    }
  }
}

void main() {
  test('the fixture covers every kind of record', () {
    expect(build6['shows'], hasLength(8));
    expect(build6['gear'], hasLength(2));
    expect(build6['saved_mixes'], hasLength(1));
    expect(build6['tours'], hasLength(2));
  });

  group('every build 6 record reads and saves back unchanged', () {
    for (final table in readers.keys) {
      for (final json in build6[table]!) {
        test('$table ${json['id']}', () {
          final model = readers[table]!(json);
          final saved = model.toJson();
          expectKeeps(json, saved, '$table/${json['id']}');
          final extra = saved.keys.toSet().difference(json.keys.toSet());
          expect(
            extra.difference(addedKeys),
            isEmpty,
            reason: 'unexpected new keys $extra',
          );
          // Saving twice changes nothing more.
          expect(
            jsonEncode(readers[table]!(saved).toJson()),
            jsonEncode(saved),
          );
        });
      }
    }
  });

  test('old records read as Runs, running Gear and running Tours', () {
    for (final j in build6['shows']!) {
      final s = Show.fromJson(j);
      expect(s.sport, Sport.run);
      expect(s.sportName, isNull);
      expect(s.extras, isNull);
    }
    for (final j in build6['gear']!) {
      expect(Gear.fromJson(j).sports, [Sport.run]);
    }
    expect(SavedMix.fromJson(build6['saved_mixes']!.single).sport, Sport.run);
    for (final j in build6['tours']!) {
      final t = Tour.fromJson(j);
      expect(t.sport, TourSport.run);
      // Running Tours keep their JSON as it was: no Genre keys at all.
      final saved = t.toJson();
      expect(saved['sport'] == null || saved['sport'] == 'run', isTrue);
    }
  });

  test('every number on an old Show reads the same', () {
    for (final j in build6['shows']!) {
      final s = Show.fromJson(j);
      expect(s.distanceMiles, j['distanceMiles']);
      expect(s.durationSeconds, j['durationSeconds']);
      expect(s.effort, j['effort']);
      expect(s.feel.name, j['feel']);
      expect(s.venue.name, j['venue']);
      expect(s.workoutType.name, j['workoutType']);
    }
  });

  test('fields from a newer build survive an edit in this one', () {
    for (final table in readers.keys) {
      for (final json in build6[table]!) {
        final future = {
          ...json,
          'fromTheFuture': {'kept': true, 'n': 3},
          'anotherNewThing': [1, 2, 3],
        };
        final saved = readers[table]!(future).toJson();
        expect(saved['fromTheFuture'], {
          'kept': true,
          'n': 3,
        }, reason: '$table/${json['id']}');
        expect(saved['anotherNewThing'], [1, 2, 3]);
      }
    }
  });

  group('a build 6 database opened by build 7', () {
    Future<Database> seeded() async {
      final db = await newDatabaseFactoryMemory().openDatabase(
        'build6-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      await db.transaction((txn) async {
        for (final table in readers.keys) {
          for (final j in build6[table]!) {
            await recordStore(table).record('${j['id']}').put(txn, j);
          }
        }
        // Build 6 had already synced up to here.
        await syncMetaStore.record('owner').put(txn, 'runner-1');
        await syncMetaStore
            .record('pull/shows')
            .put(txn, '2026-11-30T00:00:00.000Z');
      });
      return db;
    }

    Future<Map<String, Object?>> dump(Database db) async => {
      for (final table in readers.keys)
        table: {
          for (final r in await recordStore(table).find(db)) r.key: r.value,
        },
      'outbox': [for (final r in await outboxStore.find(db)) r.key],
    };

    test('reading everything writes nothing and queues nothing', () async {
      final db = await seeded();
      final before = jsonEncode(await dump(db));

      final shows = await SembastShowRepository(db).watchAll().first;
      final gear = await SembastGearRepository(db).watchAll().first;
      final mixes = await SembastSavedMixRepository(db).watchAll().first;
      final tours = await SembastTourRepository(db).watchAll().first;
      expect(shows, hasLength(7)); // the 8th is deleted
      expect(gear, hasLength(2));
      expect(mixes, hasLength(1));
      expect(tours, hasLength(2));
      for (final s in shows) {
        expect(await SembastShowRepository(db).getById(s.id), isNotNull);
      }

      expect(jsonEncode(await dump(db)), before);
      expect(await outboxStore.count(db), 0);
    });

    test('the first sync after updating pulls the whole Setlist once and '
        'changes nothing that was already right', () async {
      final db = await seeded();
      final remote = FakeRemote();
      // The server has build 6's records, plus a ride logged on the web
      // that build 6 was never sent.
      final ride = {
        ...build6['shows']!.first,
        'id': 'web-ride',
        'sport': 'ride',
        'distanceMiles': 32.0,
        'schemaVersion': 2,
      };
      for (final table in readers.keys) {
        await remote.upsert(table, [
          for (final j in [...build6[table]!, if (table == 'shows') ride])
            RemoteRow(
              id: '${j['id']}',
              data: j,
              updatedAt: DateTime.parse('${j['updatedAt']}'),
              deletedAt: j['deletedAt'] == null
                  ? null
                  : DateTime.parse('${j['deletedAt']}'),
              syncedAt: DateTime.utc(2026, 1, 1),
            ),
        ]);
      }
      final before = await dump(db);

      final engine = SyncEngine(db, remote);
      await engine.sync();
      expect(await engine.sync().then((r) => r.pulled), 0);

      final after = await dump(db);
      final showsBefore = before['shows']! as Map;
      final showsAfter = after['shows']! as Map;
      // Every build 6 record is still exactly as it was.
      for (final table in readers.keys) {
        final b = before[table]! as Map;
        final a = after[table]! as Map;
        for (final id in b.keys) {
          expect(jsonEncode(a[id]), jsonEncode(b[id]), reason: '$table/$id');
        }
      }
      // And the ride build 6 never saw is here now.
      expect(showsAfter.length, showsBefore.length + 1);
      final got = Show.fromJson(
        Map<String, Object?>.from(showsAfter['web-ride'] as Map),
      );
      expect(got.sport, Sport.ride);
      expect(got.distanceMiles, 32.0);
      expect(await outboxStore.count(db), 0);
    });
  });
}
