import 'package:cloud_firestore/cloud_firestore.dart';

import 'team_config.dart';

enum AssignmentStatus { pending, accepted, declined }

AssignmentStatus statusFromString(String? s) =>
    AssignmentStatus.values.firstWhere((v) => v.name == s, orElse: () => AssignmentStatus.pending);

/// One person in one slot on one Sunday.
/// Stored at `services/{serviceId}/assignments/{positionId}_{slotIndex}`.
/// Empty slots have no document.
class Assignment {
  const Assignment({
    required this.serviceId,
    required this.date,
    required this.teamId,
    required this.groupId,
    required this.positionId,
    required this.slotIndex,
    required this.memberId,
    this.status = AssignmentStatus.pending,
    this.published = false,
  });

  factory Assignment.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Assignment(
      serviceId: d['serviceId'] as String,
      date: d['date'] as String,
      teamId: d['teamId'] as String,
      groupId: d['groupId'] as String,
      positionId: d['positionId'] as String,
      slotIndex: (d['slotIndex'] as num).toInt(),
      memberId: d['memberId'] as String,
      status: statusFromString(d['status'] as String?),
      published: (d['published'] as bool?) ?? false,
    );
  }

  final String serviceId;

  /// Copied from the service so "my schedule" can be sorted by date.
  final String date;
  final String teamId;

  /// Copied from the team so security rules can check the Team Lead's groups.
  final String groupId;
  final String positionId;
  final int slotIndex;
  final String memberId;
  final AssignmentStatus status;

  /// Copied from the service so members only ever see published rosters.
  final bool published;

  static String docIdFor(String positionId, int slotIndex) => '${positionId}_$slotIndex';
  String get docId => docIdFor(positionId, slotIndex);

  PositionDef get position => positionById(positionId).position;

  /// Short label when the slot count isn't known ("FL3", "Usher 2", "Sound").
  String get label {
    final p = position;
    return switch (p.numbering) {
      SlotNumbering.none => p.label,
      SlotNumbering.always => p.slotLabel(slotIndex, slotIndex + 1),
      SlotNumbering.whenMany => slotIndex == 0 ? p.label : '${p.label} ${slotIndex + 1}',
    };
  }

  Map<String, dynamic> toMap() => {
        'serviceId': serviceId,
        'date': date,
        'teamId': teamId,
        'groupId': groupId,
        'positionId': positionId,
        'slotIndex': slotIndex,
        'memberId': memberId,
        'status': status.name,
        'published': published,
      };

  Assignment copyWith({String? memberId, AssignmentStatus? status, bool? published}) => Assignment(
        serviceId: serviceId,
        date: date,
        teamId: teamId,
        groupId: groupId,
        positionId: positionId,
        slotIndex: slotIndex,
        memberId: memberId ?? this.memberId,
        status: status ?? this.status,
        published: published ?? this.published,
      );
}
