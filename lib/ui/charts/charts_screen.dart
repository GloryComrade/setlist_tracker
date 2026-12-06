import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../logic/genre_stats.dart';
import '../../logic/gold_records.dart';
import '../../logic/show_math.dart';
import '../../logic/tour_stats.dart';
import '../../models/show.dart';
import '../../models/sport.dart';
import '../../models/tour.dart';
import '../../theme/app_theme.dart';
import '../records/gold_disc.dart';
import '../widgets/stage_widgets.dart';
import 'chart_widgets.dart';
import 'opening_night_countdown.dart';

/// The clock The Charts reads. Overridden in tests so weeks line up.
final chartsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// The Charts: weekly miles, Headliners, streaks and the Studio/Live split.
class ChartsScreen extends ConsumerWidget {
  const ChartsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showsAsync = ref.watch(showsProvider);
    final tour = ref.watch(activeTourProvider).value;
    final done = ref.watch(tourProgressProvider);
    final now = ref.watch(chartsClockProvider)();

    return Scaffold(
      // The tab shell paints the stage and its glow behind every tab.
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: showsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load The Charts: $e')),
          data: (shows) => _Charts(
            shows: shows.where((s) => !s.isDeleted).toList(),
            tour: tour,
            doneIds: done.keys.toSet(),
            now: now,
          ),
        ),
      ),
    );
  }
}

class _Charts extends StatefulWidget {
  const _Charts({
    required this.shows,
    required this.tour,
    required this.doneIds,
    required this.now,
  });

  final List<Show> shows;
  final Tour? tour;
  final Set<String> doneIds;
  final DateTime now;

  @override
  State<_Charts> createState() => _ChartsState();
}

/// The Genre filter's pick: one Genre, or every Genre in hours.
typedef _Pick = ({Sport? genre});

class _ChartsState extends State<_Charts> {
  /// Null until the runner picks; then their pick, while that Genre still
  /// has Shows.
  _Pick? _picked;

  @override
  Widget build(BuildContext context) {
    final shows = widget.shows;
    final tour = widget.tour;
    final now = widget.now;
    final genres = chartGenres(shows);
    final picked = _picked;
    // Run by default, so a runner's Charts look as they always have.
    final Sport? genre =
        picked != null &&
            (picked.genre == null || genres.contains(picked.genre))
        ? picked.genre
        : defaultChartGenre(shows);
    final scale = ChartScale.forGenre(genre);
    final genreTour = tourForGenre(tour, genre);
    // On the Tour: this training cycle. Before the Tour starts: the last 12
    // weeks leading into it, so earlier Headliners still show.
    final thisWeek = weekStart(now);
    final headliners = genre == null
        ? const <HeadlinerPoint>[]
        : genreHeadliners(
            shows,
            genre,
            now: now,
            tour: tour,
            since: genreTour != null && now.isBefore(genreTour.startDate)
                ? DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * 11)
                : null,
          );
    const gap = SizedBox(height: 12);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        MaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PosterHeader(
                title: 'THE CHARTS',
                children: [
                  const SizedBox(height: 10),
                  if (tour != null)
                    OpeningNightCountdown(tour: tour, now: now)
                  else
                    const Text(
                      'Every Show you play climbs The Charts.',
                      style: TextStyle(color: Colors.white, height: 1.4),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (shows.isEmpty) ...[
                const _NoShows(),
                if (headliners.isNotEmpty) ...[
                  gap,
                  _HeadlinerCard(points: headliners, now: now),
                ],
              ] else ...[
                // Only a Setlist with more than one Genre gets the filter.
                if (genres.length > 1) ...[
                  GenreFilter(
                    genres: genres,
                    selected: genre,
                    onSelected: (g) => setState(() => _picked = (genre: g)),
                  ),
                  gap,
                ],
                _StatsCard(
                  shows: shows,
                  genre: genre,
                  tour: tour,
                  doneIds: widget.doneIds,
                  now: now,
                ),
                gap,
                _WeeklyCard(
                  weeks: weeklyVolume(shows, genre, now: now, tour: tour),
                  scale: scale,
                ),
                if (genre != null) ...[
                  gap,
                  _HeadlinerCard(points: headliners, now: now, genre: genre),
                ],
                gap,
                _SplitCard(split: genreVenueSplit(shows, genre), scale: scale),
                gap,
                _GoldRecordsLink(shows: shows),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Empty state
// ---------------------------------------------------------------------------

class _NoShows extends StatelessWidget {
  const _NoShows();

  @override
  Widget build(BuildContext context) => EmptyStage(
    icon: Icons.leaderboard_outlined,
    title: 'Nothing on The Charts yet',
    message:
        'Book your first Show and your weekly miles, Headliners and '
        'streaks start charting here.',
    actionLabel: 'Book a Show',
    onAction: () => context.push('/show/new'),
  );
}

// ---------------------------------------------------------------------------
// Stat tiles
// ---------------------------------------------------------------------------

class _StatsCard extends StatelessWidget {
  const _StatsCard({
    required this.shows,
    required this.genre,
    required this.tour,
    required this.doneIds,
    required this.now,
  });

  /// Every Show: streaks count a day with a Show of any Genre.
  final List<Show> shows;

  /// The Genre on the filter; null for All Genres.
  final Sport? genre;
  final Tour? tour;
  final Set<String> doneIds;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scale = ChartScale.forGenre(genre);
    final count = genreShows(shows, genre).length;
    final week = weeklyVolume(
      shows,
      genre,
      now: now,
      tour: tour,
      weeks: 1,
    ).last;
    final streak = weekStreak(shows, now: now, tour: tour, doneIds: doneIds);
    final daily = longestDailyStreak(shows);
    final planned = week.plannedMiles;
    final stats = [
      _BigStat(
        label: 'This week',
        value: scale.short(week.totalMiles),
        unit: scale.unit,
        color: StageColors.amber,
        caption: planned != null && planned > 0
            ? 'of ${formatMiles(planned)} planned'
            : week.showCount == 1
            ? '1 Show'
            : '${week.showCount} Shows',
        semantics:
            'This week: ${scale.full(week.totalMiles)}'
            '${planned != null && planned > 0 ? ' of ${formatMiles(planned)} planned' : ''}',
      ),
      _BigStat(
        label: 'Streak',
        value: '${streak.current}',
        unit: streak.current == 1 ? 'wk' : 'wks',
        caption: 'Longest ${streak.longest}',
        semantics:
            'Week streak: ${streak.current} '
            '${streak.current == 1 ? 'week' : 'weeks'}, '
            'longest ${streak.longest}. A week counts with '
            '3 or more Shows or every Tour run done.',
      ),
      _BigStat(
        label: 'Shows',
        value: NumberFormat.decimalPattern().format(count),
        caption: 'All time',
        semantics: '$count Shows played, all time',
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                // Three columns while every label keeps whole words; at large
                // text sizes the stats stack, one per line.
                final column = (constraints.maxWidth - 48) / 3;
                final fits = _statLabels.every(
                  (l) => l
                      .toUpperCase()
                      .split(' ')
                      .every(
                        (w) =>
                            measureTextWidth(context, w, _BigStat.labelStyle) <=
                            column,
                      ),
                );
                if (!fits) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      stats[0],
                      const Divider(height: 24),
                      stats[1],
                      const Divider(height: 24),
                      stats[2],
                    ],
                  );
                }
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: stats[0]),
                      const VerticalDivider(width: 24),
                      Expanded(child: stats[1]),
                      const VerticalDivider(width: 24),
                      Expanded(child: stats[2]),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Semantics(
              container: true,
              label:
                  'Longest daily streak: $daily '
                  '${daily == 1 ? 'day' : 'days'} in a row with a Show',
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_repeat_outlined,
                      size: 18,
                      color: StageColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Back-to-back Shows, longest run',
                        style: TextStyle(
                          color: StageColors.textMuted,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    // At the largest text sizes the count shrinks
                    // rather than squeezing the label to nothing.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width / 3,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$daily ${daily == 1 ? 'day' : 'days'}',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontFeatures: StageFonts.tabular),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'A streak week has 3+ Shows or every Tour run done.',
              style: TextStyle(color: StageColors.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

const _statLabels = ['This week', 'Streak', 'Shows'];

class _BigStat extends StatelessWidget {
  const _BigStat({
    required this.label,
    required this.value,
    required this.caption,
    required this.semantics,
    this.unit,
    this.color = StageColors.text,
  });

  final String label;
  final String value;
  final String? unit;
  final String caption;
  final String semantics;
  final Color color;

  static const labelStyle = TextStyle(
    fontSize: 11,
    letterSpacing: 1.2,
    fontWeight: FontWeight.w700,
    color: StageColors.textMuted,
  );

  @override
  Widget build(BuildContext context) {
    final big = Theme.of(context).textTheme.headlineLarge
        ?.copyWith(color: color, fontFeatures: StageFonts.tabular);
    return Semantics(
      container: true,
      label: semantics,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  text: value,
                  children: [
                    if (unit != null)
                      TextSpan(
                        text: ' $unit',
                        style: big?.copyWith(fontSize: 18),
                      ),
                  ],
                ),
                style: big,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              caption,
              style: const TextStyle(
                color: StageColors.textMuted,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chart cards
// ---------------------------------------------------------------------------

class _WeeklyCard extends StatelessWidget {
  const _WeeklyCard({required this.weeks, this.scale = ChartScale.miles});
  final List<WeekMiles> weeks;

  /// Miles, yards (swims) or hours (time-only Genres and All Genres).
  final ChartScale scale;

  @override
  Widget build(BuildContext context) {
    final chart = WeeklyMilesChart(weeks: weeks, scale: scale);
    final total = weeks.fold(0.0, (s, w) => s + w.totalMiles);
    return SectionCard(
      title: 'Weekly ${scale.title.toLowerCase()}',
      // Gives way to the title at large text (a swim's yards run long).
      trailing: Flexible(
        child: Text(
          '${scale.full(total)} in ${weeks.length} wks',
          textAlign: TextAlign.end,
          style: const TextStyle(
            color: StageColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          _ChartText(child: chart),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              const LegendItem(label: 'Studio Sessions', color: studioMark),
              const LegendItem(label: 'Live Shows', color: liveMark),
              if (chart.hasPlan)
                const LegendItem(
                  label: 'Tour plan',
                  color: ghostMark,
                  kind: SwatchKind.dashed,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeadlinerCard extends StatelessWidget {
  const _HeadlinerCard({
    required this.points,
    required this.now,
    this.genre = Sport.run,
  });
  final List<HeadlinerPoint> points;
  final DateTime now;

  /// The Genre on the filter; the points are in its [ChartScale].
  final Sport genre;

  @override
  Widget build(BuildContext context) {
    final run = genre == Sport.run;
    final scale = ChartScale.forGenre(genre);
    final chart = HeadlinerChart(
      points: points,
      now: now,
      scale: scale,
      peakBand: run,
    );
    final fmt = DateFormat('EEE, MMM d');
    final longest = chart.longest;
    final next = chart.next;
    const muted = TextStyle(color: StageColors.textMuted, height: 1.4);

    return SectionCard(
      title: 'Headliners',
      child: chart.isEmpty
          ? Text(
              run
                  ? 'No Headliners yet. Log a long run as a Headliner and '
                        'watch the climb toward Opening Night.'
                  : 'No Headliners yet. Log a long ${_noun(genre)} as a '
                        'Headliner and watch it grow.',
              style: muted,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    if (longest != null)
                      StatTile(
                        label: 'Longest so far',
                        value: scale.full(longest.miles),
                      ),
                    if (next != null)
                      StatTile(
                        label: 'Next · ${fmt.format(next.date)}',
                        value: scale.full(next.miles),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                _ChartText(child: chart),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    if (chart.logged.isNotEmpty)
                      const LegendItem(
                        label: 'Played',
                        color: headlinerMark,
                        kind: SwatchKind.dot,
                      ),
                    if (chart.planned.isNotEmpty)
                      const LegendItem(
                        label: 'On the Tour',
                        color: ghostMark,
                        kind: SwatchKind.ring,
                      ),
                    if (run)
                      const LegendItem(
                        label: 'Peak 18–20 mi',
                        color: liveMark,
                        kind: SwatchKind.band,
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

/// "ride", "swim", "session": what one Show of [genre] is called in a
/// sentence.
String _noun(Sport genre) => switch (genre) {
  Sport.strength || Sport.hiit || Sport.yoga || Sport.other => 'session',
  _ => genre.label.toLowerCase(),
};

class _SplitCard extends StatelessWidget {
  const _SplitCard({required this.split, this.scale = ChartScale.miles});
  final VenueSplit split;

  /// The unit of [split]'s `*Miles` fields.
  final ChartScale scale;

  @override
  Widget build(BuildContext context) {
    final studioLead = split.studioMiles > split.liveMiles;
    final share = studioLead
        ? split.studioMilesShare
        : 1 - split.studioMilesShare;
    final pct = (share * 100).round();
    final headline = split.studioMiles == split.liveMiles
        ? 'An even split between the Studio and the stage.'
        : scale == ChartScale.hours
        ? '$pct% of your time was ${studioLead ? 'in Studio Sessions' : 'at Live Shows'}.'
        : studioLead
        ? '$pct% of your ${scale.noun} were Studio Sessions.'
        : '$pct% of your ${scale.noun} were Live Shows.';

    return SectionCard(
      title: 'Studio vs Live',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(headline, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 16),
          VenueSplitBar(
            label: scale.title,
            studio: split.studioMiles,
            live: split.liveMiles,
            format: scale.full,
          ),
          const SizedBox(height: 20),
          VenueSplitBar(
            label: 'Shows',
            studio: split.studioShows.toDouble(),
            live: split.liveShows.toDouble(),
            format: (v) => v == 1 ? '1 Show' : '${v.round()} Shows',
          ),
        ],
      ),
    );
  }
}

/// Axis labels sit in a fixed-height chart, so they grow only a little with
/// the text size; past that they would overlap and break mid-number.
class _ChartText extends StatelessWidget {
  const _ChartText({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: child);
}

// ---------------------------------------------------------------------------
// Gold Records door
// ---------------------------------------------------------------------------

class _GoldRecordsLink extends StatelessWidget {
  const _GoldRecordsLink({required this.shows});
  final List<Show> shows;

  @override
  Widget build(BuildContext context) {
    final (:pressed, :total) = goldRecordTally(shows);
    final caption = pressed == 0
        ? 'None pressed yet'
        : '$pressed of $total pressed · your best Shows';
    return Semantics(
      container: true,
      button: true,
      label: 'Gold Records, $caption',
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/backstage/gold-records'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                GoldDisc(size: 44, pressed: pressed > 0),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WholeWordsText(
                        'GOLD RECORDS',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        caption,
                        style: const TextStyle(
                          color: StageColors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: StageColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
