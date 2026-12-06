/// Words and numbers for a Tour in its own Genre: yards for a Swim Tour,
/// hours for a triathlon or a Residency, mph for rides. Running Tours read
/// exactly as before (formatMiles, formatPace).
library;

import '../models/show.dart';
import '../models/sport.dart';
import '../models/tour.dart';
import 'genre_tour_builder.dart' show formatMinutes;
import 'show_math.dart';
import 'sport_format.dart';

/// "6 mi", "1,650 yd", or the time ("45:00") for a time-only session.
String plannedAmountText(Sport s, PlannedShow p) {
  if (s.hasDistance && p.distanceMiles > 0) {
    return sportDistanceText(s, p.distanceMiles)!;
  }
  final secs = p.plannedDurationSeconds;
  if (secs != null && secs > 0) return formatMinutes(secs / 60);
  return formatMiles(p.distanceMiles);
}

/// A planned pace in the Genre's style: "9:10 /mi", "16.2 mph",
/// "1:52 /100 yd", "2:05 /500 m".
String plannedPaceText(Sport s, double secondsPerMile, {bool withUnit = true}) {
  if (s == Sport.run || s.pace == PaceStyle.perMile) {
    return formatPace(secondsPerMile, withUnit: withUnit);
  }
  final text = sportPaceText(s, 1, secondsPerMile.round()) ?? '';
  if (withUnit) return text;
  final i = text.indexOf(' ');
  return i < 0 ? text : text.substring(0, i);
}

/// The unit beside a bare pace number: "/mi", "mph", "/100 yd", "/500 m".
String paceUnit(Sport s) => switch (s.pace) {
  PaceStyle.mph => 'mph',
  PaceStyle.per100Yards => '/100 yd',
  PaceStyle.per500Meters => '/500 m',
  _ => '/mi',
};

/// A week's planned volume as the Tour counts it: miles, yards or hours.
String tourVolumeText(
  Tour tour, {
  required double miles,
  required int seconds,
  bool withUnit = true,
}) => switch (tour.sport.volume) {
  TourVolume.miles => formatMiles(miles, withUnit: withUnit),
  TourVolume.yards =>
    sportDistanceText(Sport.swim, miles, withUnit: withUnit) ??
        (withUnit ? '0 yd' : '0'),
  TourVolume.time => formatMinutes(seconds / 60),
};

/// The week's plan in the Tour's units. Planned miles round to the half
/// mile (it's a target); yards to 50; time to 5 minutes.
String weekPlanText(Tour tour, TourWeek w) => switch (tour.sport.volume) {
  TourVolume.miles => formatMiles((w.plannedMiles * 2).round() / 2),
  _ => tourVolumeText(tour, miles: w.plannedMiles, seconds: w.plannedSeconds),
};

/// The Shows that count toward [tour]: its own Genre's (a triathlon's
/// swims, rides and runs). Everything else is cross-training.
bool countsForTour(Tour tour, Show s) => tour.counts(s.sport);

/// What one session of a Genre is called mid-sentence: "run", "ride",
/// "swim", "session".
String sessionWord(Sport s) => switch (s) {
  Sport.run => 'run',
  Sport.walk => 'walk',
  Sport.hike => 'hike',
  Sport.ride => 'ride',
  Sport.swim => 'swim',
  Sport.row => 'row',
  _ => 'session',
};

/// Plural of [sessionWord].
String sessionWords(Sport s) => '${sessionWord(s)}s';

/// Logged Shows' volume in the Tour's units: miles, yards or time.
({double miles, int seconds}) loggedVolume(Iterable<Show> shows) {
  var miles = 0.0;
  var secs = 0;
  for (final s in shows) {
    miles += s.distanceMiles;
    secs += s.durationSeconds;
  }
  return (miles: miles, seconds: secs);
}
