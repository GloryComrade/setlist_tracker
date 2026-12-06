/// Screen reader wording for a Show's numbers in its own Genre: "1,650
/// yards", "18.2 miles per hour", "1 minute 52 seconds per 100 yards".
/// Runs read exactly as [spokenShowNumbers] in spoken.dart. Pure Dart.
library;

import '../models/show.dart';
import '../models/sport.dart';
import 'show_math.dart';
import 'spoken.dart';
import 'sport_format.dart';

/// "Ride, Easy, Live Show." or, for Runs, "Easy, Live Show." after the day:
/// the workout line of a Show card, spoken.
String spokenSportHeading(Show s) {
  final heading = spokenShowHeading(s.date, s.workoutType, s.venue);
  if (s.sport == Sport.run) return heading;
  // "Sunday 22. Easy, Live Show." → "Sunday 22. Ride, Easy, Live Show."
  final dot = heading.indexOf('. ');
  return '${heading.substring(0, dot + 2)}${s.sportLabel}, '
      '${heading.substring(dot + 2)}';
}

/// The numbers of a Show card, spoken in its Genre's units.
String spokenSportNumbers(Show s) {
  if (s.sport == Sport.run) {
    return spokenShowNumbers(s.distanceMiles, s.durationSeconds);
  }
  final parts = <String>[];
  final distance = showDistanceText(s);
  if (distance != null) {
    parts.add(
      s.sport.unit == DistanceUnit.yards
          ? distance.replaceFirst(RegExp(r' yd$'), ' yards')
          : spokenMiles(s.distanceMiles),
    );
  }
  final pace = _spokenPace(s);
  if (pace != null) parts.add(pace);
  parts.add(spokenDuration(s.durationSeconds));
  return '${parts.join(', ')}.';
}

String? _spokenPace(Show s) {
  final miles = s.distanceMiles;
  final secs = s.durationSeconds;
  if (miles <= 0 || secs <= 0) return null;
  switch (s.sport.pace) {
    case PaceStyle.perMile:
      return spokenPace(paceSecondsPerMileFor(miles, secs));
    case PaceStyle.mph:
      final mph = (miles / (secs / 3600)).toStringAsFixed(1);
      return '$mph miles per hour';
    case PaceStyle.per100Yards:
      final per100 = (secs / (yardsFromMiles(miles) / 100)).round();
      return '${spokenDuration(per100)} per 100 yards';
    case PaceStyle.per500Meters:
      final per500 = (secs / (miles * kMetersPerMile / 500)).round();
      return '${spokenDuration(per500)} per 500 meters';
    case PaceStyle.none:
      return null;
  }
}
