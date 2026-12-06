import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/show_math.dart';
import '../../logic/spoken.dart';
import '../../logic/sport_format.dart';
import '../../models/show.dart';
import '../../models/sport.dart';
import '../../theme/app_theme.dart';
import '../widgets/album_art.dart';
import '../widgets/genre_chips.dart';
import '../widgets/sport_glyph.dart';
import '../widgets/stage_widgets.dart';

/// One Show on the Setlist, styled like a ticket stub.
class ShowCard extends StatelessWidget {
  const ShowCard({super.key, required this.show, this.genreMark = false});
  final Show show;

  /// Puts the Genre on the stub (its glyph in the venue mark) and in the
  /// workout line. Always on for Shows that aren't Runs; the Setlist also
  /// turns it on for Runs once it holds more than one Genre, so an all-Run
  /// Setlist looks exactly as it did.
  final bool genreMark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final song = show.song;
    final run = show.sport == Sport.run;
    final genre = genreMark || !run;
    // Runs print as they always have; other Genres in their own units,
    // and time-only Genres lead with the time.
    final amount = run
        ? formatMiles(show.distanceMiles)
        : showHeadlineAmount(show);
    final pace = run ? formatPace(show.paceSecondsPerMile) : showPaceText(show);
    final timeIsAmount = !run && showDistanceText(show) == null;
    final line = genre
        ? '${show.sportLabel} · ${show.workoutType.label} · '
              '${venueName(show.sport, show.venue)}'
        : '${show.workoutType.label} · ${show.venue.label}';
    return Card(
      shape: const TicketBorder(),
      clipBehavior: Clip.antiAlias,
      // One spoken line for the whole ticket, so a screen reader says
      // "15 miles" and "9 minutes 20 seconds per mile", not "15 Michigan".
      child: Semantics(
        container: true,
        button: true,
        label: spokenShow(show),
        child: InkWell(
          onTap: () => context.push('/show/${show.id}'),
          child: ExcludeSemantics(
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Stub: the day, with the venue mark down its edge.
                  VenueStub(
                    venue: show.venue,
                    width: 64,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          formatShowDay(show.date)
                              .split(',')
                              .first
                              .toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            letterSpacing: 1,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${show.date.day}',
                            style: theme.textTheme.displaySmall?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Icon(
                          genre ? sportIcon(show.sport) : iconFor(show.venue),
                          color: markFor(show.venue),
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  line.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1,
                                    color: StageColors.textMuted,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              FeelFace(show.feel),
                            ],
                          ),
                          const SizedBox(height: 4),
                          // One line of numbers, like a ticket's print run. A
                          // long Headliner shrinks to fit rather than wrapping.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  amount,
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                        fontFeatures: StageFonts.tabular,
                                      ),
                                ),
                                if (pace != null) ...[
                                  const SizedBox(width: 14),
                                  Text(
                                    pace,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          color: StageColors.amber,
                                          fontFeatures: StageFonts.tabular,
                                        ),
                                  ),
                                ],
                                if (!timeIsAmount) ...[
                                  const SizedBox(width: 14),
                                  Text(
                                    formatDuration(show.durationSeconds),
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          color: StageColors.textMuted,
                                          fontFeatures: StageFonts.tabular,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Effort ${show.effort}/10',
                            style: const TextStyle(
                              fontSize: 13,
                              color: StageColors.textMuted,
                            ),
                          ),
                          if (song != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                if (song.albumArtUrl != null) ...[
                                  AlbumArt(
                                    url: song.albumArtUrl,
                                    size: 22,
                                    radius: 4,
                                  ),
                                  const SizedBox(width: 6),
                                ] else ...[
                                  const Icon(
                                    Icons.music_note,
                                    size: 16,
                                    color: StageColors.textMuted,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                  child: Text(
                                    '${song.title} — ${song.artist}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
