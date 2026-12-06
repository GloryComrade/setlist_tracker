/// Turning Apple Health runs into Shows. Pure functions, no plugin calls.
library;

import 'package:uuid/uuid.dart';

import '../data/health/health_source.dart';
import '../models/enums.dart';
import '../models/sport.dart';
import 'gps_math.dart';
import '../models/show.dart';
import '../models/venue_details.dart';

/// How far back the first import looks.
const healthFirstImportDays = 30;

/// Where the next import starts looking.
///
/// The first time, [healthFirstImportDays] back. After that, a day before the
/// last import, so a run still syncing from the Watch at that moment isn't
/// missed. Runs already on the Setlist are filtered out by [newHealthRuns].
DateTime healthImportStart(DateTime? lastImport, DateTime now) =>
    lastImport == null
    ? now.subtract(const Duration(days: healthFirstImportDays))
    : lastImport.subtract(const Duration(days: 1));

/// A workout worth offering: it has a time, and runs also need a distance
/// (as before Genres). Other Genres can be time only (a pool swim the watch
/// didn't count, a yoga class).
bool isImportable(HealthRun run) =>
    run.durationSeconds > 0 &&
    (run.sport != Sport.run || run.distanceMiles >= 0.01);

/// True when [show] is probably the same run, logged by hand: same day and
/// a distance within 5% (or 0.05 mi, for short runs).
bool looksLikeSameRun(HealthRun run, Show show) {
  final a = run.start;
  final b = show.date;
  if (a.year != b.year || a.month != b.month || a.day != b.day) return false;
  if (run.sport != show.sport) return false;
  if (run.distanceMiles < 0.01 && show.distanceMiles < 0.01) {
    // Time-only workouts: within 10% (or 2 minutes) of each other.
    final longer = run.durationSeconds > show.durationSeconds
        ? run.durationSeconds
        : show.durationSeconds;
    final slack = longer * 0.1 < 120 ? 120 : longer * 0.1;
    return (run.durationSeconds - show.durationSeconds).abs() <= slack;
  }
  final larger = run.distanceMiles > show.distanceMiles
      ? run.distanceMiles
      : show.distanceMiles;
  var tolerance = larger * 0.05;
  if (tolerance < 0.05) tolerance = 0.05;
  return (run.distanceMiles - show.distanceMiles).abs() <= tolerance;
}

/// The runs that aren't on the Setlist yet, newest first.
///
/// Skips runs already imported (their uuid is on a Show), runs that look like
/// a Show logged by hand, runs with no distance, and repeats in [runs].
List<HealthRun> newHealthRuns(List<HealthRun> runs, List<Show> shows) {
  final imported = {
    for (final s in shows)
      if (s.healthWorkoutId != null) s.healthWorkoutId!,
  };
  final handLogged = shows.where((s) => s.healthWorkoutId == null).toList();
  final seen = <String>{};
  final fresh = [
    for (final r in runs)
      if (isImportable(r) &&
          !imported.contains(r.uuid) &&
          seen.add(r.uuid) &&
          !handLogged.any((s) => looksLikeSameRun(r, s)))
        r,
  ];
  fresh.sort((a, b) => b.start.compareTo(a.start));
  return fresh;
}

/// Studio Session when Health says the workout was indoors, else a Live
/// Show, unless the Genre only has one of the two (Hike, Strength).
Venue venueForHealthRun(HealthRun run) {
  if (!run.sport.hasStudio) return Venue.live;
  if (!run.sport.hasLive) return Venue.studio;
  return run.indoor == true ? Venue.studio : Venue.live;
}

/// The average incline of a treadmill run, worked out from the climb Health
/// recorded: a treadmill connected to an Apple Watch (GymKit) reports its
/// elevation gain. Null when Health has no climb for the run, which is the
/// usual case: Health has no incline field of its own.
double? inclineFromHealthRun(HealthRun run) {
  if (!run.sport.hasIncline) return null;
  final gain = run.elevationGainFt;
  final miles = run.distanceMiles;
  if (gain == null || gain <= 0 || miles <= 0) return null;
  final percent = gain / (miles * 5280) * 100;
  final rounded = (percent * 10).round() / 10;
  if (rounded <= 0) return null;
  return rounded.clamp(0, StudioDetails.maxInclinePercent).toDouble();
}

/// A new Show for [run]. Workout type Easy, effort 5 and Feel "Fine" are
/// placeholders the runner can change; distance, time and (for Live Shows)
/// elevation and temperature come from Health.
Show showFromHealthRun(HealthRun run, {required DateTime now, String? id}) {
  final venue = venueForHealthRun(run);
  final temp = run.tempF;
  final gps = venue == Venue.live ? trackFromFixes(run.route) : null;
  return Show(
    id: id ?? const Uuid().v4(),
    date: run.start,
    venue: venue,
    workoutType: WorkoutType.easy,
    distanceMiles: double.parse(run.distanceMiles.toStringAsFixed(2)),
    durationSeconds: run.durationSeconds,
    effort: 5,
    feel: Feel.fine,
    studio: venue == Venue.studio
        ? StudioDetails(inclinePercent: inclineFromHealthRun(run))
        : null,
    live: venue == Venue.live
        ? LiveDetails(
            elevationGainFt: run.elevationGainFt?.roundToDouble(),
            weather: temp == null ? null : Weather(tempF: temp.roundToDouble()),
            gps: gps,
          )
        : null,
    healthWorkoutId: run.uuid,
    sport: run.sport,
    sportName: run.sport == Sport.other ? run.sportName : null,
    createdAt: now,
    updatedAt: now,
  );
}

/// Live Shows already on the Setlist from Health (imported before routes
/// came along) whose run in [runs] now has a route: each comes back with the
/// route added, ready to save. Shows that have a route are left alone.
List<Show> showsWithNewRoutes(
  List<HealthRun> runs,
  List<Show> shows, {
  required DateTime now,
}) {
  final byId = {for (final r in runs) r.uuid: r};
  final out = <Show>[];
  for (final s in shows) {
    final run = byId[s.healthWorkoutId];
    final live = s.live;
    if (run == null || s.isDeleted || s.venue != Venue.live) continue;
    if (live == null || live.gps != null) continue;
    final gps = trackFromFixes(run.route);
    if (gps == null) continue;
    out.add(
      s.copyWith(
        live: LiveDetails(
          routeName: live.routeName,
          surface: live.surface,
          elevationGainFt: live.elevationGainFt,
          weather: live.weather,
          gpxFileId: live.gpxFileId,
          gps: gps,
        ),
        updatedAt: now,
      ),
    );
  }
  return out;
}
