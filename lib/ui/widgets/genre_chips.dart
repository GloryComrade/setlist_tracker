import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../models/sport.dart';
import '../../theme/app_theme.dart';
import 'sport_glyph.dart';

/// What a venue is called for a Genre: "Trainer", "Pool", "Open water".
/// Falls back to the venue's own subtitle ("Treadmill", "Outdoor").
String venueName(Sport sport, Venue venue) =>
    (venue == Venue.studio ? sport.studio : sport.live) ?? venue.subtitle;

/// True when [sport] can happen at [venue] (a Hike has no Studio Session).
bool genreHasVenue(Sport sport, Venue venue) =>
    venue == Venue.studio ? sport.hasStudio : sport.hasLive;

/// The one venue a Genre has, or null when it has both.
Venue? onlyVenue(Sport sport) {
  if (!sport.hasStudio) return Venue.live;
  if (!sport.hasLive) return Venue.studio;
  return null;
}

/// One line on each venue card when booking a Show, in the Genre's words.
String venueBlurb(Sport sport, Venue venue) {
  final studio = venue == Venue.studio;
  return switch (sport) {
    Sport.run || Sport.walk =>
      studio
          ? 'Treadmill ${sport.label.toLowerCase()}. Log your Tracks: speed '
                'and incline for each stretch.'
          : 'Outdoor ${sport.label.toLowerCase()}. Route, surface, '
                'elevation and weather.',
    Sport.ride =>
      studio
          ? 'Trainer ride. Speed for each stretch, watts and cadence.'
          : 'Outdoor ride. Route, elevation, weather, watts and cadence.',
    Sport.swim =>
      studio
          ? 'Pool swim. Pool length, laps and stroke.'
          : 'Open water swim. Where you swam and the weather.',
    Sport.row =>
      studio
          ? 'Rowing machine. Split per 500 m and stroke rate.'
          : 'On the water. Route, weather and stroke rate.',
    Sport.hike => 'On the trail. Route, surface, elevation and weather.',
    Sport.strength => 'In the gym. Time and what you worked on.',
    Sport.hiit || Sport.yoga =>
      studio
          ? '${venueName(sport, venue)} session. Time and how it felt.'
          : 'Outdoors. Time, where and the weather.',
    Sport.other =>
      studio
          ? 'Indoors. Name it, then time and distance if it has one.'
          : 'Outdoors. Name it, then time and distance if it has one.',
  };
}

/// The Genre row at the top of Book a Show and Go Live: one chip per Genre
/// with its glyph, the picked one in amber.
class GenreChips extends StatelessWidget {
  const GenreChips({
    super.key,
    required this.genres,
    required this.selected,
    required this.onSelected,
  });

  final List<Sport> genres;
  final Sport selected;
  final ValueChanged<Sport> onSelected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Genre',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final g in genres)
            ChoiceChip(
              avatar: Icon(
                sportIcon(g),
                size: 18,
                color: g == selected
                    ? StageColors.goldInk
                    : StageColors.textMuted,
              ),
              label: Text(g.label),
              selected: g == selected,
              showCheckmark: false,
              onSelected: (_) => onSelected(g),
            ),
        ],
      ),
    );
  }
}
