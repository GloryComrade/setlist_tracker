import 'entity.dart';
import 'json_utils.dart';
import 'sport.dart';

/// A pair of shoes, a bike, a wetsuit: any kit you track miles on.
class Gear implements Entity {
  const Gear({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.brand,
    this.startingMiles = 0,
    this.retired = false,
    this.deletedAt,
    this.sports = const [Sport.run],
    this.unknownFields = const {},
  });

  static const knownKeys = {
    'schemaVersion',
    'id',
    'name',
    'brand',
    'startingMiles',
    'retired',
    'sports',
    'createdAt',
    'updatedAt',
    'deletedAt',
  };

  @override
  final String id;
  final String name;
  final String? brand;

  /// Miles already on the shoes before they were added to the app.
  final double startingMiles;
  final bool retired;

  /// The Genres it's used for. Gear from before Genres is running Gear.
  final List<Sport> sports;

  /// Fields from a newer app build, saved back untouched.
  final Map<String, Object?> unknownFields;

  /// True when it can be picked for a [sport] Show.
  bool fits(Sport sport) => sports.contains(sport);

  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime? deletedAt;

  @override
  bool get isDeleted => deletedAt != null;

  String get displayName =>
      brand == null || brand!.isEmpty ? name : '$brand $name';

  Gear copyWith({
    String? name,
    String? brand,
    double? startingMiles,
    bool? retired,
    List<Sport>? sports,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => Gear(
    id: id,
    name: name ?? this.name,
    brand: brand ?? this.brand,
    startingMiles: startingMiles ?? this.startingMiles,
    retired: retired ?? this.retired,
    sports: sports ?? this.sports,
    unknownFields: unknownFields,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
  );

  @override
  Map<String, Object?> toJson() => {
    ...unknownFields,
    'schemaVersion': kSchemaVersion,
    'id': id,
    'name': name,
    'brand': brand,
    'startingMiles': startingMiles,
    'retired': retired,
    'sports': [for (final s in sports) s.name],
    'createdAt': utcString(createdAt),
    'updatedAt': utcString(updatedAt),
    'deletedAt': deletedAt == null ? null : utcString(deletedAt!),
  };

  factory Gear.fromJson(Map<String, Object?> json) {
    final created = parseDate(json['createdAt']) ?? DateTime.now().toUtc();
    return Gear(
      id: '${json['id']}',
      name: asStringOrNull(json['name']) ?? 'Gear',
      brand: asStringOrNull(json['brand']),
      startingMiles: asDouble(json['startingMiles']),
      retired: json['retired'] == true,
      sports: _sports(json['sports']),
      unknownFields: {
        for (final e in json.entries)
          if (!knownKeys.contains(e.key)) e.key: e.value,
      },
      createdAt: created,
      updatedAt: parseDate(json['updatedAt']) ?? created,
      deletedAt: parseDate(json['deletedAt']),
    );
  }

  static List<Sport> _sports(Object? raw) {
    if (raw is! List) return const [Sport.run];
    final out = <Sport>[];
    for (final v in raw) {
      for (final s in Sport.values) {
        if (s.name == v && !out.contains(s)) out.add(s);
      }
    }
    return out.isEmpty ? const [Sport.run] : out;
  }
}
