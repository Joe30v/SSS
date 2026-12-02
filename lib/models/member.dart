import 'package:cloud_firestore/cloud_firestore.dart';

import 'catalog.dart';
import 'team_config.dart';

enum Role { pending, member, lead, admin }

Role roleFromString(String? s) => Role.values.firstWhere((r) => r.name == s, orElse: () => Role.pending);

String roleLabel(Role r) => switch (r) {
      Role.pending => 'Waiting for approval',
      Role.member => 'Member',
      Role.lead => 'Team Lead',
      Role.admin => 'Admin',
    };

/// A person in the church team. Stored at `users/{uid}`.
class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    this.role = Role.pending,
    this.leads = const [],
    this.positions = const [],
    this.requested = const [],
    this.onboarded = false,
    this.joined,
  });

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return AppUser(
      uid: doc.id,
      name: (d['name'] as String?)?.trim().isNotEmpty == true ? d['name'] as String : 'New member',
      email: (d['email'] as String?) ?? '',
      role: roleFromString(d['role'] as String?),
      leads: List<String>.from(d['leads'] ?? const []),
      positions: List<String>.from(d['positions'] ?? const []),
      requested: List<String>.from(d['requested'] ?? const []),
      onboarded: (d['onboarded'] as bool?) ?? false,
      joined: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  final String uid;
  final String name;
  final String email;
  final Role role;

  /// Group ids this person leads (see [Catalog.groups]). Only used when [role] is lead.
  final List<String> leads;

  /// Skills this person can serve in (see [Catalog.qualificationLabels]).
  final List<String> positions;

  /// What they said they can serve in when they signed up, for the Admin to check.
  final List<String> requested;

  /// They finished the first-time sign-up (name and what they serve).
  final bool onboarded;

  /// When they first signed in.
  final DateTime? joined;

  bool get isAdmin => role == Role.admin;
  bool get isLead => role == Role.lead;
  bool get isLeader => isAdmin || isLead;
  bool get isApproved => role != Role.pending;

  /// Team ids this person can edit on a roster.
  Set<String> get editableTeamIds => isAdmin
      ? catalog.allTeams.map((t) => t.id).toSet()
      : isLead
          ? catalog.allTeams.where((t) => leads.contains(t.groupId)).map((t) => t.id).toSet()
          : <String>{};

  bool canEditTeam(String teamId) => editableTeamIds.contains(teamId);

  bool canServe(PositionDef p) => positions.contains(p.qualification);

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts[1][0] : '')).toUpperCase();
  }

  String get leadsLabel => leads.map((g) => groupById(g).short).join(' & ');

  Map<String, dynamic> toMap() => {
        'name': name,
        'email': email,
        'role': role.name,
        'leads': leads,
        'positions': positions,
      };

  AppUser copyWith({String? name, Role? role, List<String>? leads, List<String>? positions}) => AppUser(
        uid: uid,
        name: name ?? this.name,
        email: email,
        role: role ?? this.role,
        leads: leads ?? this.leads,
        positions: positions ?? this.positions,
        requested: requested,
        onboarded: onboarded,
        joined: joined,
      );
}
