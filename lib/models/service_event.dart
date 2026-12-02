import 'package:cloud_firestore/cloud_firestore.dart';

import 'catalog.dart';
import 'team_config.dart';

/// One Sunday Service or special event (Christmas Service, Youth Night…).
/// Its [type] decides which teams serve. On a Sunday, Service 1 and Service 2
/// share one team; only MC is per service.
/// Stored at `services/{id}` (see [idFor]). Its roster is in `services/{id}/assignments`.
class ServiceEvent {
  const ServiceEvent({
    required this.id,
    required this.date,
    this.type = EventType.sunday,
    this.title = 'Sunday Service',
    this.published = false,
    this.notes = '',
    this.slotCounts = const {},
  });

  factory ServiceEvent.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return ServiceEvent(
      id: doc.id,
      date: d['date'] as String,
      type: (d['type'] as String?) ?? EventType.sunday,
      title: (d['title'] as String?) ?? 'Sunday Service',
      published: (d['published'] as bool?) ?? false,
      notes: (d['notes'] as String?) ?? '',
      slotCounts: {
        for (final e in ((d['slotCounts'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt(),
      },
    );
  }

  final String id;

  /// 'YYYY-MM-DD'
  final String date;

  /// The [EventType] id. Sunday Service unless the Admin picked another kind.
  final String type;
  final String title;

  bool get isSunday => type == EventType.sunday;

  /// One of each kind of event per day: Sundays keep the plain date as their
  /// id ('2026-12-06'); other events add their type ('2026-12-25_christmas').
  static String idFor(String date, String type) => type == EventType.sunday ? date : '${date}_$type';

  /// The teams serving at this event, each with only the positions used here.
  List<TeamDef> get teams => catalog.teamsFor(type);

  /// Drafts are only visible to Admins and Team Leads.
  final bool published;
  final String notes;

  /// How many slots each position has this Sunday, when it differs from the default.
  final Map<String, int> slotCounts;

  int slotCount(PositionDef p, TeamConfig config) {
    final limits = config.limitsFor(p);
    final n = slotCounts[p.id] ?? config.usualFor(p);
    return n.clamp(limits.min, limits.max);
  }

  Map<String, dynamic> toMap() => {
        'date': date,
        'type': type,
        'title': title,
        'published': published,
        'notes': notes,
        'slotCounts': slotCounts,
      };
}
