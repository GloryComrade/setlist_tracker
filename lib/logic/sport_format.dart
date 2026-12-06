/// Distance and pace text for every Genre. Every Show stores miles; this is
/// the one place that turns them into what each Genre reads in: yards for
/// swims, mph for rides, per 500 m for rows. Runs read exactly as before
/// (formatMiles and formatPace).
library;

import '../models/show.dart';
import '../models/sport.dart';
import 'show_math.dart';

/// "6.2 mi", "1,650 yd", or null for time-only Genres and empty distances.
String? sportDistanceText(Sport sport, double miles, {bool withUnit = true}) {
  if (!sport.hasDistance || miles <= 0) return null;
  if (sport.unit == DistanceUnit.yards) {
    final yd = yardsFromMiles(miles);
    final text = _thousands(yd);
    return withUnit ? '$text yd' : text;
  }
  return formatMiles(miles, withUnit: withUnit);
}

/// The unit word beside a distance field: "mi", "yd" or null.
String? sportDistanceUnit(Sport sport) => switch (sport.unit) {
  DistanceUnit.miles => 'mi',
  DistanceUnit.yards => 'yd',
  DistanceUnit.none => null,
};

/// Pace (or speed) in the Genre's style, or null when there's none.
///
/// Run, Walk, Hike: "8:42 /mi". Ride: "18.2 mph". Swim: "1:52 /100 yd".
/// Row: "2:05 /500 m".
String? sportPaceText(Sport sport, double miles, int seconds) {
  if (miles <= 0 || seconds <= 0) return null;
  switch (sport.pace) {
    case PaceStyle.perMile:
      return formatPace(paceSecondsPerMileFor(miles, seconds));
    case PaceStyle.mph:
      return '${(miles / (seconds / 3600)).toStringAsFixed(1)} mph';
    case PaceStyle.per100Yards:
      final per100 = seconds / (yardsFromMiles(miles) / 100);
      return '${_clock(per100)} /100 yd';
    case PaceStyle.per500Meters:
      final per500 = seconds / (miles * kMetersPerMile / 500);
      return '${_clock(per500)} /500 m';
    case PaceStyle.none:
      return null;
  }
}

/// A Show's distance text in its Genre ([sportDistanceText]).
String? showDistanceText(Show show, {bool withUnit = true}) =>
    sportDistanceText(show.sport, show.distanceMiles, withUnit: withUnit);

/// A Show's pace text in its Genre ([sportPaceText]).
String? showPaceText(Show show) =>
    sportPaceText(show.sport, show.distanceMiles, show.durationSeconds);

/// The short line for a card or a push: "6.2 mi", "1,650 yd", or the time
/// for time-only Genres ("45:00").
String showHeadlineAmount(Show show) =>
    showDistanceText(show) ?? formatDuration(show.durationSeconds);

int yardsFromMiles(double miles) => (miles * kYardsPerMile).round();

double milesFromYards(num yards) => yards / kYardsPerMile;

String _clock(double seconds) {
  final total = seconds.round();
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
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
