import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/gps/live_recorder.dart';
import '../../data/providers.dart';
import '../../logic/show_math.dart';
import '../../logic/sport_format.dart';
import '../../models/enums.dart';
import '../../models/show.dart';
import '../../models/sport.dart';
import '../../theme/app_theme.dart';
import '../widgets/sport_glyph.dart';
import '../widgets/stage_widgets.dart';
import '../../data/sync/sync_controller.dart';
import 'pass_nudge.dart';
import 'show_card.dart';

/// Which Shows the Setlist is showing.
enum SetlistFilter { all, studio, live }

final setlistFilterProvider =
    NotifierProvider<SetlistFilterNotifier, SetlistFilter>(
      SetlistFilterNotifier.new,
    );

class SetlistFilterNotifier extends Notifier<SetlistFilter> {
  @override
  SetlistFilter build() => SetlistFilter.all;
  void set(SetlistFilter f) => state = f;
}

/// Which Genre the Setlist is showing. Null: every Genre.
final setlistGenreProvider = NotifierProvider<SetlistGenreNotifier, Sport?>(
  SetlistGenreNotifier.new,
);

class SetlistGenreNotifier extends Notifier<Sport?> {
  @override
  Sport? build() => null;
  void set(Sport? s) => state = s;
}

/// The Genres on the Setlist, in the app's order.
List<Sport> setlistGenres(List<Show> shows) {
  final have = {for (final s in shows) s.sport};
  return [
    for (final s in Sport.values)
      if (have.contains(s)) s,
  ];
}

/// A week's (or the header's) total: miles for Runs exactly as before;
/// one Genre in its own unit ("3,200 yd"); time when there's no distance
/// to add up or the Genres are mixed.
String weekTotalText(List<Show> shows) {
  final miles = shows.fold<double>(0, (sum, s) => sum + s.distanceMiles);
  final sports = {for (final s in shows) s.sport};
  if (sports.isEmpty || (sports.length == 1 && sports.first == Sport.run)) {
    return formatMiles(miles);
  }
  final seconds = shows.fold<int>(0, (sum, s) => sum + s.durationSeconds);
  if (sports.length == 1) {
    return sportDistanceText(sports.first, miles) ?? hoursText(seconds);
  }
  return hoursText(seconds);
}

/// Time on stage as words, so it never reads as a pace: "3 hr 34 min",
/// "45 min", "2 hr".
String hoursText(int seconds) {
  final minutes = (seconds / 60).round();
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h hr' : '$h hr $m min';
}

/// The Setlist's main action. It lives on the tab shell's Scaffold (not the
/// Setlist's own) so snack bars such as "Show booked." lift it instead of
/// covering it.
class BookShowButton extends ConsumerWidget {
  const BookShowButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = FloatingActionButton.extended(
      heroTag: 'book-a-show',
      onPressed: () => context.push('/show/new'),
      icon: const Icon(Icons.add),
      label: const Text(
        'Book a Show',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
    );
    if (!ref.watch(locationSourceProvider).available) return book;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [const GoLiveButton(), const SizedBox(height: 12), book],
    );
  }
}

/// iPhone only: opens On Stage to record a Live Show with GPS. A quiet
/// outlined button beside Book a Show, which stays the main action. While a
/// run is going (or waiting to be booked) it says so and takes you back.
class GoLiveButton extends ConsumerWidget {
  const GoLiveButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(liveRecorderProvider);
    final (String label, IconData icon) = switch (st.phase) {
      RecorderPhase.recording => ('Live now', Icons.graphic_eq),
      RecorderPhase.paused => ('Paused: back On Stage', Icons.pause),
      RecorderPhase.ended => ('Book your Live Show', Icons.flag_outlined),
      _ => ('Go Live', Icons.my_location),
    };
    final live = st.hasRun;
    return FloatingActionButton.extended(
      heroTag: 'go-live',
      onPressed: () => context.push(
        st.phase == RecorderPhase.ended ? '/show/new?live=1' : '/live',
      ),
      backgroundColor: StageColors.surface,
      foregroundColor: live ? StageColors.magenta : StageColors.text,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: live ? StageColors.magenta : StageColors.outline,
          width: live ? 2 : 1,
        ),
      ),
      icon: Icon(icon),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}

/// Home screen: every Show, newest first, grouped by week.
class SetlistScreen extends ConsumerWidget {
  const SetlistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showsAsync = ref.watch(showsProvider);
    final filter = ref.watch(setlistFilterProvider);
    final genreFilter = ref.watch(setlistGenreProvider);
    final signedIn = ref.watch(
      syncControllerProvider.select((s) => s.signedIn),
    );

    return Scaffold(
      // The tab shell paints the stage and its glow behind every tab.
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: showsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) =>
              Center(child: Text('Could not load the Setlist: $e')),
          data: (shows) {
            final genres = setlistGenres(shows);
            // The Genre filter only shows with more than one Genre; a Genre
            // that's gone from the Setlist stops filtering.
            final genre = genres.length > 1 && genres.contains(genreFilter)
                ? genreFilter
                : null;
            final byGenre = genre == null
                ? shows
                : shows.where((s) => s.sport == genre).toList();
            final visible = switch (filter) {
              SetlistFilter.all => byGenre,
              SetlistFilter.studio =>
                byGenre.where((s) => s.venue == Venue.studio).toList(),
              SetlistFilter.live =>
                byGenre.where((s) => s.venue == Venue.live).toList(),
            };
            final list = CustomScrollView(
              // Lets pull to refresh work even when the list is short.
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  sliver: SliverToBoxAdapter(child: _Header(shows: shows)),
                ),
                SliverToBoxAdapter(child: PassNudge(showCount: shows.length)),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: _FilterChips(
                      value: filter,
                      onChanged: (f) =>
                          ref.read(setlistFilterProvider.notifier).set(f),
                      genres: genres,
                      genre: genre,
                      onGenre: (g) =>
                          ref.read(setlistGenreProvider.notifier).set(g),
                    ),
                  ),
                ),
                if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyState(filtered: shows.isNotEmpty),
                  )
                else
                  ..._weekSlivers(visible, genreMark: genres.length > 1),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            );
            return MaxWidth(
              child: signedIn
                  // Signed in: pull down to sync with your Backstage Pass.
                  ? RefreshIndicator(
                      onRefresh: ref
                          .read(syncControllerProvider.notifier)
                          .syncNow,
                      child: list,
                    )
                  : list,
            );
          },
        ),
      ),
    );
  }

  List<Widget> _weekSlivers(List<Show> shows, {required bool genreMark}) {
    final weeks = <DateTime, List<Show>>{};
    for (final s in shows) {
      weeks.putIfAbsent(weekStart(s.date), () => []).add(s);
    }
    final fmt = DateFormat('MMM d');
    return [
      for (final entry in weeks.entries) ...[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'WEEK OF ${fmt.format(entry.key).toUpperCase()}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      color: StageColors.textMuted,
                    ),
                  ),
                ),
                Text(
                  weekTotalText(entry.value),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: StageColors.amber,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.separated(
            itemCount: entry.value.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) =>
                ShowCard(show: entry.value[i], genreMark: genreMark),
          ),
        ),
      ],
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.shows});
  final List<Show> shows;

  @override
  Widget build(BuildContext context) {
    final thisWeek = weekStart(DateTime.now());
    final weekShows = shows.where((s) => !s.date.isBefore(thisWeek)).toList();
    final n = weekShows.length;
    return PosterHeader(
      title: 'THE SETLIST',
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                shows.isEmpty
                    ? 'Every run is a Show. Book your first one.'
                    : weekShows.any((s) => s.sport != Sport.run)
                    // Mixed Genres: the count first, then the time.
                    ? '$n ${n == 1 ? 'Show' : 'Shows'} this week · '
                          '${weekTotalText(weekShows)}'
                    : '${weekTotalText(weekShows)} this week across $n '
                          '${n == 1 ? 'Show' : 'Shows'}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  fontFeatures: StageFonts.tabular,
                ),
              ),
            ),
            IconButton(
              tooltip: 'The Calendar',
              color: Colors.white,
              icon: const Icon(Icons.calendar_month_outlined),
              onPressed: () => context.push('/calendar'),
            ),
          ],
        ),
      ],
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.value,
    required this.onChanged,
    required this.genres,
    required this.genre,
    required this.onGenre,
  });
  final SetlistFilter value;
  final ValueChanged<SetlistFilter> onChanged;

  /// The Genres on the Setlist. With more than one, a Genre filter leads
  /// the row.
  final List<Sport> genres;
  final Sport? genre;
  final ValueChanged<Sport?> onGenre;

  @override
  Widget build(BuildContext context) {
    const labels = {
      SetlistFilter.all: 'All Shows',
      SetlistFilter.studio: 'Studio Sessions',
      SetlistFilter.live: 'Live Shows',
    };
    // One row that scrolls sideways on narrow phones instead of wrapping.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (genres.length > 1)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _GenreFilter(
                genres: genres,
                value: genre,
                onChanged: onGenre,
              ),
            ),
          for (final f in SetlistFilter.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(labels[f]!),
                selected: value == f,
                showCheckmark: false,
                onSelected: (_) => onChanged(f),
              ),
            ),
        ],
      ),
    );
  }
}

/// "All Genres ▾": a chip that opens a menu of the Setlist's Genres. Amber
/// while it filters, like the other chips.
class _GenreFilter extends StatelessWidget {
  const _GenreFilter({
    required this.genres,
    required this.value,
    required this.onChanged,
  });
  final List<Sport> genres;
  final Sport? value;
  final ValueChanged<Sport?> onChanged;

  @override
  Widget build(BuildContext context) {
    final picked = value;
    final fg = picked == null ? StageColors.text : StageColors.goldInk;
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.queue_music, size: 18),
          trailingIcon: picked == null
              ? const Icon(Icons.check, size: 18, color: StageColors.amber)
              : null,
          onPressed: () => onChanged(null),
          child: const Text('All Genres'),
        ),
        for (final g in genres)
          MenuItemButton(
            leadingIcon: SportGlyph(g, size: 18),
            trailingIcon: picked == g
                ? const Icon(Icons.check, size: 18, color: StageColors.amber)
                : null,
            onPressed: () => onChanged(g),
            child: Text(g.plural),
          ),
      ],
      builder: (context, menu, _) => ChoiceChip(
        avatar: Icon(
          picked == null ? Icons.queue_music : sportIcon(picked),
          size: 18,
          color: picked == null ? StageColors.textMuted : fg,
        ),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(picked == null ? 'All Genres' : picked.plural),
            const SizedBox(width: 2),
            Icon(Icons.arrow_drop_down, size: 18, color: fg),
          ],
        ),
        tooltip: 'Genre',
        selected: picked != null,
        showCheckmark: false,
        onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.filtered});
  final bool filtered;

  // The floating Book a Show button is the action here, so none is repeated.
  @override
  Widget build(BuildContext context) => EmptyStage(
    icon: Icons.queue_music,
    title: filtered ? 'No Shows like that yet' : 'No Shows yet',
    message: filtered
        ? 'Try another filter.'
        : 'Book your first one and start the Setlist.',
  );
}
