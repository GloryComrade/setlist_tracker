/// "Your Genres": the Genres a runner logs, for the Book a Show chip row,
/// Go Live, Gear and Saved Mixes.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/show.dart';
import '../../models/sport.dart';
import '../providers.dart';
import 'app_settings.dart';

/// The Genres picked in Settings plus every Genre already on the Setlist
/// (a Health import of a new Genre brings it in this way), last used first.
/// Genres never logged follow in the app's own order.
///
/// [shows] are newest first, as the Setlist keeps them.
List<Sport> orderYourGenres(List<Sport> picked, List<Show> shows) {
  final out = <Sport>[];
  for (final s in shows) {
    if (!s.isDeleted && !out.contains(s.sport)) out.add(s.sport);
  }
  for (final s in Sport.values) {
    if (picked.contains(s) && !out.contains(s)) out.add(s);
  }
  return out.isEmpty ? const [Sport.run] : out;
}

/// The Genres with at least one Show on the Setlist. They always stay in
/// Your Genres.
Set<Sport> loggedGenres(List<Show> shows) => {
  for (final s in shows)
    if (!s.isDeleted) s.sport,
};

final yourGenresProvider = Provider<List<Sport>>((ref) {
  final picked = ref.watch(appSettingsProvider.select((s) => s.genres));
  final shows = ref.watch(showsProvider).value ?? const <Show>[];
  return orderYourGenres(picked, shows);
});
