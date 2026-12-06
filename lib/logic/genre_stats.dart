/// The Charts by Genre: which Genres a Setlist has, what unit each one
/// charts in, and weekly volume, Headliners and the Studio/Live split for
/// one Genre (or every Genre, in hours).
///
/// Runs chart exactly as before Genres: for [Sport.run] these hand the Runs
/// straight to the functions in tour_stats.dart. Nothing here is stored.
library;

import '../models/enums.dart';
import '../models/show.dart';
import '../models/sport.dart';
import '../models/tour.dart';
import 'show_math.dart';
import 'sport_format.dart';
import 'tour_stats.dart';

/// Every Genre with a (not deleted) Show, in [Sport] order.
List<Sport> chartGenres(Iterable<Show> shows) {
  final have = {
    for (final s in shows)
      if (!s.isDeleted) s.sport,
  };
  return [
    for (final g in Sport.values)
      if (have.contains(g)) g,
  ];
}

/// The Genre The Charts opens on: Run whenever there are Runs (so a
/// runner's Charts look as they always have), else the Genre with the most
/// Shows.
Sport defaultChartGenre(Iterable<Show> shows) {
  final counts = <Sport, int>{};
  for (final s in shows) {
    if (!s.isDeleted) counts[s.sport] = (counts[s.sport] ?? 0) + 1;
  }
  if (counts.isEmpty || counts.containsKey(Sport.run)) return Sport.run;
  var top = Sport.values.firstWhere(counts.containsKey);
  for (final g in Sport.values) {
    if ((counts[g] ?? 0) > counts[top]!) top = g;
  }
  return top;
}

/// The unit a chart is drawn in.
enum ChartScale {
  /// Run, Walk, Hike, Ride, Row and Other: miles.
  miles('mi', 'miles', 'Miles'),

  /// Swim: yards.
  yards('yd', 'yards', 'Yards'),

  /// Strength, HIIT, Yoga, and All Genres: hours, so a long ride doesn't
  /// swamp a run.
  hours('hr', 'time', 'Hours');

  const ChartScale(this.unit, this.noun, this.title);

  /// "mi", "yd", "hr".
  final String unit;

  /// "Your miles", "your yards", "your time".
  final String noun;

  /// "Miles", "Yards", "Hours": card titles and bar labels.
  final String title;

  /// [genre]'s scale; null (All Genres) charts hours.
  static ChartScale forGenre(Sport? genre) => switch (genre?.unit) {
    null || DistanceUnit.none => ChartScale.hours,
    DistanceUnit.yards => ChartScale.yards,
    DistanceUnit.miles => ChartScale.miles,
  };

  /// What one Show adds in this unit.
  double amount(Show s) => switch (this) {
    ChartScale.miles => s.distanceMiles,
    ChartScale.yards => yardsFromMiles(s.distanceMiles).toDouble(),
    ChartScale.hours => s.durationSeconds / 3600,
  };

  /// The number alone, for axes and tight spots: "12.4", "1,650", "1.5".
  String short(double v) => switch (this) {
    ChartScale.miles => formatMiles(v, withUnit: false),
    ChartScale.yards => _thousands(v.round()),
    ChartScale.hours => _oneDecimal(v),
  };

  /// Axis labels: like [short], but thousands of yards as "2.5k".
  String axis(double v) => this == ChartScale.yards && v >= 1000
      ? '${_oneDecimal(v / 1000)}k'
      : short(v);

  /// With the unit: "12.4 mi", "1,650 yd", "1.5 hr".
  String full(double v) => switch (this) {
    ChartScale.miles => formatMiles(v),
    _ => '${short(v)} $unit',
  };

  /// A round step for axis lines: about four lines across [top]. Miles use
  /// the same steps as before Genres.
  double niceStep(double top) {
    final steps = switch (this) {
      ChartScale.miles => const [2.0, 5.0, 10.0, 20.0, 25.0, 50.0],
      ChartScale.yards => const [
        250.0,
        500.0,
        1000.0,
        2000.0,
        2500.0,
        5000.0,
        10000.0,
        20000.0,
        25000.0,
        50000.0,
      ],
      ChartScale.hours => const [1.0, 2.0, 5.0, 10.0, 20.0, 25.0, 50.0],
    };
    for (final s in steps) {
      if (top / s <= 4) return s;
    }
    return steps.last * 2;
  }

  /// The top of an empty chart, so its lines still read as this unit.
  double get emptyTop => switch (this) {
    ChartScale.miles => 8,
    ChartScale.yards => 2000,
    ChartScale.hours => 4,
  };
}

/// [shows] of [genre] (every Genre when null), not deleted.
List<Show> genreShows(Iterable<Show> shows, Sport? genre) => [
  for (final s in shows)
    if (!s.isDeleted && (genre == null || s.sport == genre)) s,
];

/// The Tour that charts with [genre]: a Tour counts only its own Genre's
/// Shows. A triathlon mixes three Genres, so it charts with none of them.
Tour? tourForGenre(Tour? tour, Sport? genre) =>
    tour != null && genre != null && tour.sport.sport == genre ? tour : null;

/// Weekly volume for [genre] in its [ChartScale], oldest week first. The
/// fields of [WeekMiles] hold that unit (yards, hours) for other Genres.
/// For Run this is exactly [weeklyMileage] of the Runs.
List<WeekMiles> weeklyVolume(
  Iterable<Show> shows,
  Sport? genre, {
  required DateTime now,
  Tour? tour,
  int weeks = 12,
}) {
  final pool = genreShows(shows, genre);
  final scale = ChartScale.forGenre(genre);
  if (scale == ChartScale.miles) {
    return weeklyMileage(
      pool,
      now: now,
      tour: tourForGenre(tour, genre),
      weeks: weeks,
    );
  }
  final thisWeek = weekStart(now);
  final starts = [
    for (var i = weeks - 1; i >= 0; i--)
      DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * i),
  ];
  final studio = {for (final s in starts) s: 0.0};
  final live = {for (final s in starts) s: 0.0};
  final count = {for (final s in starts) s: 0};
  for (final s in pool) {
    final w = weekStart(s.date);
    if (!count.containsKey(w)) continue;
    count[w] = count[w]! + 1;
    final v = scale.amount(s);
    if (s.venue == Venue.studio) {
      studio[w] = studio[w]! + v;
    } else {
      live[w] = live[w]! + v;
    }
  }
  return [
    for (final w in starts)
      WeekMiles(
        weekStart: w,
        studioMiles: studio[w]!,
        liveMiles: live[w]!,
        showCount: count[w]!,
      ),
  ];
}

/// Headliners of [genre] in its [ChartScale] (`miles` holds that unit).
/// For Run this is exactly [headlinerProgression] of the Runs, with the
/// Tour's upcoming Headliners.
List<HeadlinerPoint> genreHeadliners(
  Iterable<Show> shows,
  Sport genre, {
  required DateTime now,
  Tour? tour,
  DateTime? since,
}) {
  final pool = genreShows(shows, genre);
  final t = tourForGenre(tour, genre);
  final scale = ChartScale.forGenre(genre);
  if (scale == ChartScale.miles) {
    return headlinerProgression(pool, now: now, tour: t, since: since);
  }
  final from = since ?? t?.startDate;
  return [
    for (final s in pool)
      if (s.workoutType == WorkoutType.long &&
          (from == null ||
              !DateTime(s.date.year, s.date.month, s.date.day).isBefore(from)))
        HeadlinerPoint(
          date: DateTime(s.date.year, s.date.month, s.date.day),
          miles: scale.amount(s),
          planned: false,
        ),
  ]..sort((a, b) => a.date.compareTo(b.date));
}

/// Studio Sessions vs Live Shows for [genre] in its [ChartScale] (the
/// `*Miles` fields hold that unit). For Run this is [venueSplit] of the Runs.
VenueSplit genreVenueSplit(Iterable<Show> shows, Sport? genre) {
  final pool = genreShows(shows, genre);
  final scale = ChartScale.forGenre(genre);
  if (scale == ChartScale.miles) return venueSplit(pool);
  var sv = 0.0, lv = 0.0;
  var sc = 0, lc = 0;
  for (final s in pool) {
    if (s.venue == Venue.studio) {
      sv += scale.amount(s);
      sc++;
    } else {
      lv += scale.amount(s);
      lc++;
    }
  }
  return VenueSplit(
    studioMiles: sv,
    liveMiles: lv,
    studioShows: sc,
    liveShows: lc,
  );
}

String _oneDecimal(double v) {
  final r = (v * 10).round() / 10;
  return r == r.roundToDouble() ? '${r.toInt()}' : r.toStringAsFixed(1);
}

String _thousands(int n) {
  final s = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}
