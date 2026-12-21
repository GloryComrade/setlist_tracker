import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:setlist_tracker/data/gps/live_recorder.dart';
import 'package:setlist_tracker/logic/gps_math.dart';
import 'package:setlist_tracker/models/gps_track.dart';

/// The run being recorded is saved in pieces, so a long run doesn't rewrite
/// itself every few seconds.
void main() {
  final start = DateTime.utc(2026, 12, 1, 14);

  void addFixes(LiveRecording r, int from, int to) {
    for (var i = from; i < to; i++) {
      r.points.add(
        RecordedPoint(
          fix: GpsPoint(
            lat: 40 + i / 1e5,
            lng: -105,
            time: start.add(Duration(seconds: i)),
          ),
          movingSeconds: i.toDouble(),
          distanceM: i * 3.0,
          segment: 0,
        ),
      );
    }
  }

  Future<Database> db(String name) =>
      newDatabaseFactoryMemory().openDatabase(name);

  test('saves as it goes and comes back whole after a restart', () async {
    final d = await db('pieces.db');
    final store = SembastRecordingStore(d);
    final rec = LiveRecording.start(start);
    for (final n in [10, 95, 100, 101, 350]) {
      addFixes(rec, rec.points.length, n);
      await store.save(rec);
      // A fresh store reads what a restarted app would.
      final back = (await SembastRecordingStore(d).load())!;
      expect(back.toJson(), rec.toJson());
    }
  });

  test('a restarted app keeps adding to the same run', () async {
    final d = await db('restart.db');
    final rec = LiveRecording.start(start);
    addFixes(rec, 0, 250);
    await SembastRecordingStore(d).save(rec);
    final store = SembastRecordingStore(d);
    final back = (await store.load())!;
    addFixes(back, 250, 320);
    await store.save(back);
    expect((await store.load())!.points, hasLength(320));
  });

  test('a new, shorter run leaves nothing of the last one', () async {
    final d = await db('second.db');
    final store = SembastRecordingStore(d);
    final long = LiveRecording.start(start);
    addFixes(long, 0, 350);
    await store.save(long);
    final short = LiveRecording.start(start.add(const Duration(days: 1)));
    addFixes(short, 0, 20);
    await store.save(short);
    expect((await store.load())!.toJson(), short.toJson());
    await store.clear();
    expect(await store.load(), isNull);
  });

  test('reads a run saved by an older build', () async {
    final d = await db('old.db');
    final rec = LiveRecording.start(start);
    addFixes(rec, 0, 30);
    await StoreRef<String, Object?>('live_recording')
        .record('current')
        .put(d, rec.toJson());
    final store = SembastRecordingStore(d);
    expect((await store.load())!.toJson(), rec.toJson());
  });
}
