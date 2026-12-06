import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../logic/gold_records.dart';
import '../../models/show.dart';
import '../../models/sport.dart';
import '../../theme/app_theme.dart';
import '../widgets/sport_glyph.dart';
import '../widgets/stage_widgets.dart';
import 'gold_disc.dart';

final _showDay = DateFormat('EEE, MMM d, y');
final _weekDay = DateFormat('MMM d, y');
final _month = DateFormat('MMMM y');

/// A record set in the last two weeks gets a "NEW" stamp.
const _freshFor = Duration(days: 14);

/// Gold Records: personal records from every logged Show.
class GoldRecordsScreen extends ConsumerStatefulWidget {
  const GoldRecordsScreen({super.key});

  @override
  ConsumerState<GoldRecordsScreen> createState() => _GoldRecordsScreenState();
}

class _GoldRecordsScreenState extends ConsumerState<GoldRecordsScreen> {
  RecordScope _scope = RecordScope.all;

  @override
  Widget build(BuildContext context) {
    final showsAsync = ref.watch(showsProvider);
    return Scaffold(
      appBar: AppBar(leading: backButtonFor(context, fallback: '/backstage')),
      body: showsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load your Shows: $e')),
        data: (shows) => _body(context, shows),
      ),
    );
  }

  Widget _body(BuildContext context, List<Show> shows) {
    final genres = recordGenres(shows);
    // One Genre (every Setlist from before Genres) keeps the page as it
    // was: Run's three groups and no Genre headings.
    final multi = genres.length > 1;
    var pressed = 0, total = 0;
    final sections = <Widget>[];
    for (final genre in genres) {
      if (genre == Sport.run) {
        final records = computeGoldRecords(shows, scope: _scope);
        final kinds = RecordKind.values
            .where((k) => k.appliesTo(_scope))
            .toList();
        pressed += kinds.where(records.containsKey).length;
        total += kinds.length;
        if (multi) sections.add(_GenreHeading(genre, first: sections.isEmpty));
        for (final group in RecordGroup.values) {
          sections.addAll([
            SizedBox(height: multi ? 16 : 28),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text(
                group.label.toUpperCase(),
                style: multi
                    ? _groupLabel
                    : Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            _RecordCard(
              rows: [
                for (final kind in kinds.where((k) => k.group == group))
                  _RecordRow.run(kind: kind, record: records[kind]),
              ],
            ),
          ]);
        }
      } else {
        final records = computeSportRecords(shows, genre, scope: _scope);
        final slots = sportRecordSlots(genre)
            .where((s) => s.appliesTo(_scope))
            .toList();
        pressed += slots.where((s) => records.containsKey(s.kind)).length;
        total += slots.length;
        sections.addAll([
          _GenreHeading(genre, first: sections.isEmpty),
          const SizedBox(height: 12),
          _RecordCard(
            rows: [
              for (final slot in slots)
                _RecordRow.sport(slot: slot, record: records[slot.kind]),
            ],
          ),
        ]);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        MaxWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FoilHeader(pressed: pressed, total: total),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in RecordScope.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s.label),
                          selected: _scope == s,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _scope = s),
                        ),
                      ),
                  ],
                ),
              ),
              ...sections,
              if (genres.contains(Sport.run)) ...[
                const SizedBox(height: 20),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Race times use a Show’s average pace, worked out to the '
                    'race distance. The app logs one distance and time per '
                    'Show, so these are estimates, not split times.',
                    style: TextStyle(
                      color: StageColors.textMuted,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Run's group labels when the page has more than one Genre: tracked micro
/// labels, so the Genre heading above them stays the bigger title.
const _groupLabel = TextStyle(
  color: StageColors.textMuted,
  fontSize: 11,
  fontWeight: FontWeight.w800,
  letterSpacing: 1.2,
);

/// A Genre's heading on a page with more than one Genre: its glyph and its
/// name in poster caps ("RIDES").
class _GenreHeading extends StatelessWidget {
  const _GenreHeading(this.genre, {required this.first});
  final Sport genre;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineMedium;
    return Padding(
      padding: EdgeInsets.only(left: 4, top: first ? 28 : 36),
      child: Semantics(
        header: true,
        label: '${genre.label} records',
        excludeSemantics: true,
        child: Row(
          children: [
            SportGlyph(genre, size: 26, color: StageColors.text),
            const SizedBox(width: 10),
            Flexible(
              child: WholeWordsText(
                _heading(genre).toUpperCase(),
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Runs", "Rides", "Strength", "HIIT": the plural, without "sessions".
  static String _heading(Sport g) => switch (g) {
    Sport.strength || Sport.hiit || Sport.yoga => g.label,
    Sport.other => 'Other',
    _ => g.plural,
  };
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.rows});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 72),
          row,
        ],
      ],
    ),
  );
}

class _FoilHeader extends StatelessWidget {
  const _FoilHeader({required this.pressed, required this.total});
  final int pressed;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = pressed == 0
        ? 'Every Show you log can press a record.'
        : pressed == total
        ? 'All $total records pressed.'
        : '$pressed of $total records pressed.';
    return PosterSurface.foil(
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GOLD RECORDS',
                  style: theme.textTheme.displayMedium?.copyWith(
                    color: GoldColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  line,
                  style: const TextStyle(
                    color: GoldColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const GoldDisc(size: 64),
        ],
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow._({
    required this.title,
    required this.howToSet,
    required this.record,
  });

  _RecordRow.run({required RecordKind kind, required GoldRecord? record})
    : this._(
        title: kind.title,
        howToSet: kind.howToSet,
        record: record == null
            ? null
            : (
                value: record.value,
                detail: record.detail,
                date: record.date,
                show: record.show,
                when: switch (kind) {
                  RecordKind.biggestWeek =>
                    'Week of ${_weekDay.format(record.date)}',
                  RecordKind.biggestMonth => _month.format(record.date),
                  _ => _showDay.format(record.date),
                },
              ),
      );

  _RecordRow.sport({
    required SportRecordSlot slot,
    required SportRecord? record,
  }) : this._(
         title: slot.title,
         howToSet: slot.howToSet,
         record: record == null
             ? null
             : (
                 value: record.value,
                 detail: record.detail,
                 date: record.date,
                 show: record.show,
                 when: slot.kind == SportRecordKind.busiestWeek
                     ? 'Week of ${_weekDay.format(record.date)}'
                     : _showDay.format(record.date),
               ),
       );

  final String title;
  final String howToSet;
  final _Pressed? record;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final theme = Theme.of(context);
    final titleStyle = const TextStyle(
      fontWeight: FontWeight.w700,
      color: StageColors.text,
    );
    const muted = TextStyle(color: StageColors.textMuted, fontSize: 13);

    if (r == null) {
      return Semantics(
        label: '$title: not pressed yet. $howToSet',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              const GoldDisc(size: 40, pressed: false),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: titleStyle.copyWith(color: StageColors.textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text('Not pressed yet. $howToSet', style: muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final fresh = DateTime.now().difference(r.date) < _freshFor;
    final show = r.show;
    return Semantics(
      button: show != null,
      label:
          '$title: ${r.value}. ${r.detail ?? ''} ${r.when}'
          '${fresh ? '. New' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: show == null ? null : () => context.push('/show/${show.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              const GoldDisc(size: 40),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: Text(title, style: titleStyle)),
                        if (fresh) ...[
                          const SizedBox(width: 8),
                          const _NewStamp(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r.value,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: GoldColors.mid,
                        fontFeatures: StageFonts.tabular,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [r.detail, r.when].whereType<String>().join(' · '),
                      style: muted,
                    ),
                  ],
                ),
              ),
              if (show != null)
                const Icon(Icons.chevron_right, color: StageColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pressed record, whatever its Genre.
typedef _Pressed = ({
  String value,
  String? detail,
  DateTime date,
  Show? show,
  String when,
});

class _NewStamp extends StatelessWidget {
  const _NewStamp();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: StageColors.amber,
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Text(
      'NEW',
      style: TextStyle(
        color: StageColors.goldInk,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
      ),
    ),
  );
}
