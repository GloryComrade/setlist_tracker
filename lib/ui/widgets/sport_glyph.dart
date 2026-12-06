import 'package:material_ui/material_ui.dart';

import '../../models/sport.dart';

/// The icon for each Genre. One place, so the Setlist, Charts, Calendar and
/// The Crew all draw the same glyph.
IconData sportIcon(Sport sport) => switch (sport) {
  Sport.run => Icons.directions_run,
  Sport.walk => Icons.directions_walk,
  Sport.hike => Icons.hiking,
  Sport.ride => Icons.directions_bike,
  Sport.swim => Icons.pool,
  Sport.row => Icons.rowing,
  Sport.strength => Icons.fitness_center,
  Sport.hiit => Icons.bolt,
  Sport.yoga => Icons.self_improvement,
  Sport.other => Icons.sports,
};

/// A Genre's glyph with its name for screen readers.
class SportGlyph extends StatelessWidget {
  const SportGlyph(
    this.sport, {
    super.key,
    this.size = 18,
    this.color,
    this.label,
  });

  final Sport sport;
  final double size;
  final Color? color;

  /// Read aloud instead of the Genre's name, e.g. "Pickleball".
  final String? label;

  @override
  Widget build(BuildContext context) => Icon(
    sportIcon(sport),
    size: size,
    color: color,
    semanticLabel: label ?? sport.label,
  );
}
