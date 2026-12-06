/// Tour types: which Genre a Tour trains for, and what its Opening Night is.
///
/// Saved top level on the Tour as `sport` (a [TourSport.name]) and `event`
/// (a [TourEvent.key]). The server reads both from there: it hides Tours
/// whose sport isn't "run" from older app builds and sends them on Crew Tour
/// summaries. A Tour with no `sport` is a running Tour, which is every Tour
/// booked before Genres; running Tours write neither field, so they save
/// exactly as before.
library;

import 'sport.dart';
import 'tour.dart';

/// How a Tour measures its weeks.
enum TourVolume {
  /// Miles (Run, Walk, Hike, Ride, Row).
  miles,

  /// Yards (Swim).
  yards,

  /// Time (Triathlon and Residencies).
  time,
}

enum TourSport {
  run('Run', Sport.run, 'From a 5K to a marathon'),
  walk('Walk', Sport.walk, 'A 5K to a marathon, walked'),
  hike('Hike', Sport.hike, 'Your big hike: miles and climb'),
  ride('Ride', Sport.ride, '25 miles to a century'),
  swim('Swim', Sport.swim, '500 yards to 2.4 miles open water'),
  row('Row', Sport.row, 'A 2K test to a half marathon row'),
  triathlon('Triathlon', null, 'Swim, ride, run: Sprint to Full'),
  strength('Strength', Sport.strength, 'A Residency: 4 to 12 weeks'),
  hiit('HIIT', Sport.hiit, 'A Residency: 4 to 12 weeks'),
  yoga('Yoga', Sport.yoga, 'A Residency: 4 to 12 weeks');

  const TourSport(this.label, this.sport, this.subtitle);
  final String label;

  /// The one Genre this Tour trains. Null for a triathlon.
  final Sport? sport;

  /// One line for the Genre card in Book The Tour.
  final String subtitle;

  bool get isRun => this == TourSport.run;
  bool get isTriathlon => this == TourSport.triathlon;

  /// Strength, HIIT and Yoga: no race, a Residency ending on Closing Night.
  bool get isResidency =>
      this == TourSport.strength ||
      this == TourSport.hiit ||
      this == TourSport.yoga;

  /// The Genres whose Shows count toward this Tour.
  List<Sport> get sports =>
      isTriathlon ? const [Sport.swim, Sport.ride, Sport.run] : [sport!];

  bool counts(Sport s) => sports.contains(s);

  /// The Genre a Planned Show of this Tour is, when it doesn't say.
  Sport get mainSport => sport ?? Sport.ride;

  TourVolume get volume => switch (this) {
    TourSport.swim => TourVolume.yards,
    TourSport.triathlon ||
    TourSport.strength ||
    TourSport.hiit ||
    TourSport.yoga => TourVolume.time,
    _ => TourVolume.miles,
  };

  /// "Opening Night", or "Closing Night" for a Residency.
  String get finale => isResidency ? 'Closing Night' : 'Opening Night';

  /// Events for Opening Night. Empty for Residencies; running uses
  /// [RaceDistance].
  List<TourEvent> get events => [
    for (final e in TourEvent.values)
      if (e.tourSport == this) e,
  ];

  /// Missing or unknown names are running Tours: every Tour before Genres.
  static TourSport fromName(String? name) => TourSport.values.firstWhere(
    (v) => v.name == name,
    orElse: () => TourSport.run,
  );

  /// The Tour type for a single Genre, or null (Other has no Tour).
  static TourSport? forSport(Sport s) {
    for (final t in TourSport.values) {
      if (t.sport == s) return t;
    }
    return null;
  }
}

/// One leg of a triathlon, in miles.
typedef TriLegs = ({double swim, double ride, double run});

/// Opening Night for a non-running Tour. Distances are miles, like every
/// distance the app stores; the screen converts (lib/logic/sport_format.dart).
enum TourEvent {
  walk5k('5k', TourSport.walk, '5K walk', '5K', 3.10686),
  walk10k('10k', TourSport.walk, '10K walk', '10K', 6.21371),
  walkHalf('half', TourSport.walk, 'Half marathon walk', 'Half', 13.1094),
  walkMarathon('marathon', TourSport.walk, 'Marathon walk', 'Marathon', 26.2),

  /// Miles and climb come from the quiz ([TourSetup.eventMiles],
  /// [TourSetup.eventClimbFeet]).
  bigHike('bigHike', TourSport.hike, 'Your big hike', 'Big hike', 0),

  ride25('25mi', TourSport.ride, '25 mile ride', '25 mi', 25),
  halfCentury(
    'halfCentury',
    TourSport.ride,
    'Half century',
    'Half century',
    50,
  ),
  metricCentury(
    'metricCentury',
    TourSport.ride,
    'Metric century',
    'Metric century',
    62.1,
  ),
  century('century', TourSport.ride, 'Century', 'Century', 100),

  swim500('500yd', TourSport.swim, '500 yard swim', '500 yd', 500 / 1760),
  swimMile('mile', TourSport.swim, '1 mile swim', 'Mile', 1),
  swimOpenWater(
    'openWater',
    TourSport.swim,
    '2.4 mile open water swim',
    '2.4 mi open water',
    2.4,
  ),

  row2k('2k', TourSport.row, '2K test', '2K', 2000 / 1609.344),
  row5k('5k', TourSport.row, '5K row', '5K', 5000 / 1609.344),
  rowHalf(
    'half',
    TourSport.row,
    'Half marathon row',
    'Half',
    21097.5 / 1609.344,
  ),

  triSprint('sprint', TourSport.triathlon, 'Sprint triathlon', 'Sprint', 0),
  triOlympic('olympic', TourSport.triathlon, 'Olympic triathlon', 'Olympic', 0),
  tri703('70.3', TourSport.triathlon, '70.3 triathlon', '70.3', 0),
  triFull('full', TourSport.triathlon, 'Full triathlon', 'Full', 0);

  const TourEvent(
    this.key,
    this.tourSport,
    this.label,
    this.shortLabel,
    this.miles,
  );

  /// Saved as the Tour's top-level `event`, e.g. "century".
  final String key;
  final TourSport tourSport;
  final String label;
  final String shortLabel;

  /// The event's distance in miles (0 for a hike, which the runner sets,
  /// and for a triathlon, which has [legs]).
  final double miles;

  /// Swim, ride and run miles of a triathlon; null for other events.
  TriLegs? get legs => switch (this) {
    TourEvent.triSprint => (swim: 750 / 1609.344, ride: 12.4, run: 3.1),
    TourEvent.triOlympic => (swim: 1500 / 1609.344, ride: 24.8, run: 6.2),
    TourEvent.tri703 => (swim: 1.2, ride: 56, run: 13.1),
    TourEvent.triFull => (swim: 2.4, ride: 112, run: 26.2),
    _ => null,
  };

  /// The running distance a Walk event shares its plan rules with.
  RaceDistance? get raceDistance => switch (this) {
    TourEvent.walk5k => RaceDistance.fiveK,
    TourEvent.walk10k => RaceDistance.tenK,
    TourEvent.walkHalf => RaceDistance.half,
    TourEvent.walkMarathon => RaceDistance.marathon,
    _ => null,
  };

  /// The event saved as [key] for a [sport] Tour, or null.
  static TourEvent? fromKey(TourSport sport, String? key) {
    for (final e in TourEvent.values) {
      if (e.tourSport == sport && e.key == key) return e;
    }
    return null;
  }
}
