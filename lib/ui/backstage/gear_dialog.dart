import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../models/gear.dart';
import '../../models/sport.dart';
import '../../theme/app_theme.dart';
import '../widgets/sport_glyph.dart';

/// Add or edit Gear. Returns the Gear to save, or null when cancelled.
///
/// [genres] are the runner's Genres to pick from (Your Genres); with only
/// one, the dialog doesn't ask and the Gear stays as it was (running Gear
/// by default). [initialSports] is what new Gear is for, e.g. the Genre of
/// the Show being booked.
Future<Gear?> showGearDialog(
  BuildContext context, {
  Gear? existing,
  List<Sport> genres = const [Sport.run],
  List<Sport>? initialSports,
}) {
  return showDialog<Gear>(
    context: context,
    builder: (_) => _GearDialog(
      existing: existing,
      genres: genres,
      initialSports: initialSports,
    ),
  );
}

class _GearDialog extends StatefulWidget {
  const _GearDialog({this.existing, required this.genres, this.initialSports});
  final Gear? existing;
  final List<Sport> genres;
  final List<Sport>? initialSports;

  @override
  State<_GearDialog> createState() => _GearDialogState();
}

class _GearDialogState extends State<_GearDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _brand = TextEditingController(text: widget.existing?.brand ?? '');
  late final _miles = TextEditingController(
    text: widget.existing == null
        ? '0'
        : widget.existing!.startingMiles.toStringAsFixed(1),
  );

  late final Set<Sport> _sports = {
    ...widget.existing?.sports ?? widget.initialSports ?? const [Sport.run],
  };

  /// The Genres offered: Your Genres plus any this Gear is already for.
  late final List<Sport> _choices = [
    for (final s in Sport.values)
      if (widget.genres.contains(s) || _sports.contains(s)) s,
  ];

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _miles.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final now = DateTime.now();
    final e = widget.existing;
    final brand = _brand.text.trim();
    final sports = [
      for (final s in Sport.values)
        if (_sports.contains(s)) s,
    ];
    final miles = double.tryParse(_miles.text) ?? 0;
    Navigator.of(context).pop(
      e == null
          ? Gear(
              id: const Uuid().v4(),
              name: _name.text.trim(),
              brand: brand.isEmpty ? null : brand,
              startingMiles: miles,
              sports: sports,
              createdAt: now,
              updatedAt: now,
            )
          // An edit keeps what this dialog doesn't touch, including fields
          // from newer builds.
          : Gear(
              id: e.id,
              name: _name.text.trim(),
              brand: brand.isEmpty ? null : brand,
              startingMiles: miles,
              retired: e.retired,
              sports: sports,
              unknownFields: e.unknownFields,
              createdAt: e.createdAt,
              updatedAt: now,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // Scrolls at large text sizes instead of overflowing.
      scrollable: true,
      title: Text(widget.existing == null ? 'New Gear' : 'Edit Gear'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _brand,
                decoration: const InputDecoration(
                  labelText: 'Brand',
                  hintText: 'e.g. Brooks',
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'e.g. Ghost 17',
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Give it a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _miles,
                decoration: const InputDecoration(
                  labelText: 'Miles already on them',
                  suffixText: 'mi',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
              ),
              if (_choices.length > 1) ...[
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'FOR',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: StageColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in _choices)
                        FilterChip(
                          avatar: Icon(
                            sportIcon(s),
                            size: 18,
                            color: _sports.contains(s)
                                ? StageColors.goldInk
                                : StageColors.textMuted,
                          ),
                          label: Text(s.label),
                          selected: _sports.contains(s),
                          showCheckmark: false,
                          // At least one Genre stays picked.
                          onSelected: (on) => setState(() {
                            if (on) {
                              _sports.add(s);
                            } else if (_sports.length > 1) {
                              _sports.remove(s);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save Gear')),
      ],
    );
  }
}

/// Asks for a single line of text (used for naming a Saved Mix).
Future<String?> showNameDialog(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: label),
        textCapitalization: TextCapitalization.words,
        onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
