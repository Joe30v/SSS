/// The church's serving teams and positions.
///
/// This is the default set-up. The Admin can change each position's min / max
/// in the app; those changes are stored in Firestore at `config/teams` and
/// applied on top of these defaults through [TeamConfig].
library;

enum SlotNumbering {
  /// One slot, no number ("Drums").
  none,

  /// Always numbered ("FL1, FL2, FL3", "Usher 1…").
  always,

  /// Numbered only when there is more than one ("Sound" → "Sound 1, Sound 2").
  whenMany,
}

class PositionDef {
  const PositionDef(
    this.id,
    this.label, {
    String? qualification,
    this.min = 1,
    int? defaultCount,
    this.max = 1,
    this.numbering = SlotNumbering.none,
    this.shortPrefix,
  })  : qualification = qualification ?? id,
        defaultCount = defaultCount ?? min;

  /// Unique id, used in Firestore assignment docs.
  final String id;
  final String label;

  /// Which skill a member needs to fill it. Several positions can share one
  /// skill (SL and FL both need 'vocal'; Cam 1 and Cam 2 both need 'cam').
  final String qualification;
  final int min;
  final int defaultCount;
  final int max;
  final SlotNumbering numbering;

  /// Prefix used when numbering without a space, e.g. "FL" → "FL1".
  final String? shortPrefix;

  String slotLabel(int index, int count) {
    switch (numbering) {
      case SlotNumbering.always:
        return shortPrefix != null ? '$shortPrefix${index + 1}' : '$label ${index + 1}';
      case SlotNumbering.whenMany:
        return count > 1 ? '$label ${index + 1}' : label;
      case SlotNumbering.none:
        return label;
    }
  }
}

class TeamDef {
  const TeamDef({
    required this.id,
    required this.name,
    required this.short,
    required this.groupId,
    required this.positions,
  });

  final String id;
  final String name;
  final String short;

  /// The serving group this team belongs to. A Team Lead leads groups.
  final String groupId;
  final List<PositionDef> positions;
}

/// A serving group: what a Team Lead is responsible for and the only part of
/// the roster they can see and edit.
class TeamGroup {
  const TeamGroup(this.id, this.name, this.short);
  final String id;
  final String name;
  final String short;
}

const kGroups = <TeamGroup>[
  TeamGroup('pw', 'Praise & Worship', 'P&W'),
  TeamGroup('service', 'MC, Preacher & Translator', 'MC & Preacher'),
  TeamGroup('sound', 'Sound System', 'Sound'),
  TeamGroup('lcd', 'LCD', 'LCD'),
  TeamGroup('lighting', 'Lighting', 'Lighting'),
  TeamGroup('runner', 'Runner', 'Runner'),
  TeamGroup('live', 'Live Team', 'Live'),
  TeamGroup('photo', 'Photographer', 'Photo'),
  TeamGroup('usher', 'Usher · Welcome Team', 'Usher'),
];

const kTeams = <TeamDef>[
  TeamDef(id: 'band', name: 'Praise & Worship · Band', short: 'P&W Band', groupId: 'pw', positions: [
    PositionDef('acoustic', 'Acoustic'),
    PositionDef('bass', 'Bass'),
    PositionDef('drums', 'Drums'),
    PositionDef('electric', 'Electric Guitar'),
    PositionDef('keyboard', 'Keyboard'),
    PositionDef('piano', 'Piano'),
    PositionDef('tracker', 'Tracker (MD)'),
  ]),
  TeamDef(id: 'vocal', name: 'Praise & Worship · Vocal', short: 'P&W Vocal', groupId: 'pw', positions: [
    PositionDef('sl', 'SL', qualification: 'vocal'),
    PositionDef('fl', 'FL', qualification: 'vocal', min: 3, max: 8, numbering: SlotNumbering.always, shortPrefix: 'FL'),
  ]),
  TeamDef(id: 'service', name: 'MC, Preacher & Translator', short: 'MC/Preacher', groupId: 'service', positions: [
    PositionDef('mc1', 'MC · Service 1', qualification: 'mc'),
    PositionDef('mc2', 'MC · Service 2', qualification: 'mc'),
    PositionDef('preacher', 'Preacher'),
    PositionDef('translator', 'Translator', max: 2, numbering: SlotNumbering.whenMany),
  ]),
  TeamDef(id: 'sound', name: 'Sound System', short: 'Sound', groupId: 'sound', positions: [
    PositionDef('sound', 'Sound', max: 4, numbering: SlotNumbering.whenMany),
  ]),
  TeamDef(id: 'lcd', name: 'LCD', short: 'LCD', groupId: 'lcd', positions: [
    PositionDef('lcd', 'LCD', max: 4, numbering: SlotNumbering.whenMany),
  ]),
  TeamDef(id: 'runner', name: 'Runner', short: 'Runner', groupId: 'runner', positions: [
    PositionDef('runner', 'Runner', max: 2, numbering: SlotNumbering.whenMany),
  ]),
  TeamDef(id: 'lighting', name: 'Lighting', short: 'Lighting', groupId: 'lighting', positions: [
    PositionDef('lighting', 'Lighting', max: 2, numbering: SlotNumbering.whenMany),
  ]),
  TeamDef(id: 'live', name: 'Live Team', short: 'Live', groupId: 'live', positions: [
    PositionDef('live_mix', 'Live Sound Mixing'),
    PositionDef('lead_live', 'Lead Live'),
    PositionDef('cam1', 'Cam 1', qualification: 'cam'),
    PositionDef('cam2', 'Cam 2', qualification: 'cam'),
  ]),
  TeamDef(id: 'photo', name: 'Photographer', short: 'Photo', groupId: 'photo', positions: [
    PositionDef('photo', 'Photographer'),
  ]),
  TeamDef(id: 'usher', name: 'Usher · Welcome Team', short: 'Usher', groupId: 'usher', positions: [
    PositionDef('usher_lead', 'Lead'),
    PositionDef('usher', 'Usher', min: 5, max: 15, numbering: SlotNumbering.always),
  ]),
];

/// Human labels for each skill, grouped for the Admin's member editor.
const kQualificationLabels = <String, String>{
  'acoustic': 'Acoustic',
  'bass': 'Bass',
  'drums': 'Drums',
  'electric': 'Electric Guitar',
  'keyboard': 'Keyboard',
  'piano': 'Piano',
  'tracker': 'Tracker (MD)',
  'vocal': 'Vocals',
  'mc': 'MC',
  'preacher': 'Preacher',
  'translator': 'Translator',
  'sound': 'Sound',
  'lcd': 'LCD',
  'runner': 'Runner',
  'lighting': 'Lighting',
  'live_mix': 'Live Sound Mixing',
  'lead_live': 'Lead Live',
  'cam': 'Live Camera',
  'photo': 'Photographer',
  'usher_lead': 'Usher Lead',
  'usher': 'Usher',
};

const kQualificationGroups = <String, List<String>>{
  'Praise & Worship': ['acoustic', 'bass', 'drums', 'electric', 'keyboard', 'piano', 'tracker', 'vocal'],
  'MC, Preacher & Translator': ['mc', 'preacher', 'translator'],
  'Production': ['sound', 'lcd', 'runner', 'lighting'],
  'Live & Photo': ['live_mix', 'lead_live', 'cam', 'photo'],
  'Usher · Welcome': ['usher_lead', 'usher'],
};

TeamDef teamById(String id) => kTeams.firstWhere((t) => t.id == id);
TeamGroup groupById(String id) => kGroups.firstWhere((g) => g.id == id);

/// Finds a position and the team it belongs to.
({TeamDef team, PositionDef position}) positionById(String id) {
  for (final t in kTeams) {
    for (final p in t.positions) {
      if (p.id == id) return (team: t, position: p);
    }
  }
  throw ArgumentError('Unknown position $id');
}

class PositionLimits {
  const PositionLimits(this.min, this.max);
  final int min;
  final int max;

  Map<String, dynamic> toMap() => {'min': min, 'max': max};
}

/// Team set-up with the Admin's overrides applied.
class TeamConfig {
  const TeamConfig([this.overrides = const {}]);

  factory TeamConfig.fromMap(Map<String, dynamic>? data) {
    final raw = (data?['limits'] as Map<String, dynamic>?) ?? {};
    return TeamConfig({
      for (final e in raw.entries)
        e.key: PositionLimits((e.value['min'] as num).toInt(), (e.value['max'] as num).toInt()),
    });
  }

  final Map<String, PositionLimits> overrides;

  PositionLimits limitsFor(PositionDef p) => overrides[p.id] ?? PositionLimits(p.min, p.max);

  Map<String, dynamic> toMap() => {
        'limits': {for (final e in overrides.entries) e.key: e.value.toMap()},
      };
}
