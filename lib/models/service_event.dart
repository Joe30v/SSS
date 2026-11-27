import 'package:cloud_firestore/cloud_firestore.dart';

import 'team_config.dart';

/// One Sunday. Service 1 and Service 2 share one team; only MC is per service.
/// Stored at `services/{id}`. Its roster lives in `services/{id}/assignments`.
class ServiceEvent {
  const ServiceEvent({
    required this.id,
    required this.date,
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
      title: (d['title'] as String?) ?? 'Sunday Service',
      published: (d['published'] as bool?) ?? false,
      notes: (d['notes'] as String?) ?? '',
      slotCounts: {
        for (final e in ((d['slotCounts'] as Map<String, dynamic>?) ?? const {}).entries) e.key: (e.value as num).toInt(),
      },
    );
  }

  final String id;

  /// 'YYYY-MM-DD'
  final String date;
  final String title;

  /// Drafts are only visible to Admins and Team Leads.
  final bool published;
  final String notes;

  /// How many slots each position has this Sunday, when it differs from the default.
  final Map<String, int> slotCounts;

  int slotCount(PositionDef p, TeamConfig config) {
    final limits = config.limitsFor(p);
    final n = slotCounts[p.id] ?? p.defaultCount;
    return n.clamp(limits.min, limits.max);
  }

  Map<String, dynamic> toMap() => {
        'date': date,
        'title': title,
        'published': published,
        'notes': notes,
        'slotCounts': slotCounts,
      };
}
