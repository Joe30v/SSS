import 'team_config.dart';

/// A kind of event (Sunday Service, Christmas Service, Youth Night…) and the
/// teams that serve at it. Sunday Service is the default and starts with every
/// standard team.
class EventType {
  const EventType({required this.id, required this.name, required this.teamIds});

  factory EventType.fromMap(Map<dynamic, dynamic> m) => EventType(
        id: m['id'] as String,
        name: (m['name'] as String?) ?? m['id'] as String,
        teamIds: List<String>.from((m['teamIds'] as List?) ?? const []),
      );

  static const sunday = 'sunday';

  final String id;
  final String name;
  final List<String> teamIds;

  bool get isDefault => id == sunday;

  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'teamIds': teamIds};

  EventType copyWith({String? name, List<String>? teamIds}) =>
      EventType(id: id, name: name ?? this.name, teamIds: teamIds ?? this.teamIds);
}

/// A team the Admin added (e.g. Choir). It is also a group a Team Lead can lead.
class CustomTeam {
  const CustomTeam({required this.id, required this.name});

  factory CustomTeam.fromMap(Map<dynamic, dynamic> m) =>
      CustomTeam(id: m['id'] as String, name: (m['name'] as String?) ?? m['id'] as String);

  final String id;
  final String name;

  Map<String, dynamic> toMap() => {'id': id, 'name': name};
}

/// A role the Admin added. On a team the Admin added, it shows wherever that
/// team is on. On a standard team it only shows at the event types in
/// [events], so adding Candle Lighter for Christmas leaves Sunday unchanged.
/// Its id is also the skill people need to serve it.
class CustomRole {
  const CustomRole({
    required this.id,
    required this.label,
    required this.teamId,
    this.min = 1,
    this.max = 1,
    this.events,
  });

  factory CustomRole.fromMap(Map<dynamic, dynamic> m) => CustomRole(
        id: m['id'] as String,
        label: (m['label'] as String?) ?? m['id'] as String,
        teamId: m['teamId'] as String,
        min: ((m['min'] as num?) ?? 1).toInt(),
        max: ((m['max'] as num?) ?? 1).toInt(),
        events: (m['events'] as List?)?.cast<String>().toList(),
      );

  final String id;
  final String label;
  final String teamId;
  final int min;
  final int max;
  final List<String>? events;

  PositionDef toPosition() => PositionDef(
        id,
        label,
        min: min,
        max: max,
        numbering: max > 1 ? SlotNumbering.whenMany : SlotNumbering.none,
        events: events,
        custom: true,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'teamId': teamId,
        'min': min,
        'max': max,
        if (events != null) 'events': events,
      };

  CustomRole withEvents(List<String>? events) =>
      CustomRole(id: id, label: label, teamId: teamId, min: min, max: max, events: events);
}

/// Every team, position and event type: the standard Sunday set-up
/// (team_config.dart) plus what the Admin added, stored at `config/catalog`.
class Catalog {
  Catalog({this.customTeams = const [], this.roles = const [], List<EventType> eventTypes = const []})
      : _storedEvents = eventTypes;

  factory Catalog.fromMap(Map<String, dynamic>? d) => Catalog(
        customTeams: [for (final m in (d?['teams'] as List?) ?? const []) CustomTeam.fromMap(m as Map)],
        roles: [for (final m in (d?['roles'] as List?) ?? const []) CustomRole.fromMap(m as Map)],
        eventTypes: [for (final m in (d?['events'] as List?) ?? const []) EventType.fromMap(m as Map)],
      );

  static final builtIn = Catalog();

  final List<CustomTeam> customTeams;
  final List<CustomRole> roles;
  final List<EventType> _storedEvents;

  Map<String, dynamic> toMap() => {
        'teams': [for (final t in customTeams) t.toMap()],
        'roles': [for (final r in roles) r.toMap()],
        'events': [for (final e in _storedEvents) e.toMap()],
      };

  /// Every team with every position, whatever event it's used at.
  late final List<TeamDef> allTeams = [
    for (final t in kTeams)
      _rolesOf(t.id).isEmpty ? t : t.withPositions([...t.positions, ..._rolesOf(t.id)]),
    for (final c in customTeams)
      TeamDef(id: c.id, name: c.name, short: c.name, groupId: c.id, positions: _rolesOf(c.id), custom: true),
  ];

  List<PositionDef> _rolesOf(String teamId) => [for (final r in roles) if (r.teamId == teamId) r.toPosition()];

  late final Map<String, TeamDef> _teams = {for (final t in allTeams) t.id: t};
  late final Map<String, ({TeamDef team, PositionDef position})> _positions = {
    for (final t in allTeams)
      for (final p in t.positions) p.id: (team: t, position: p),
  };

  /// What a Team Lead can lead: the standard groups, and each team the Admin added.
  late final List<TeamGroup> groups = [
    ...kGroups,
    for (final c in customTeams) TeamGroup(c.id, c.name, c.name),
  ];

  /// Sunday Service first, then the Admin's event types.
  late final List<EventType> eventTypes = [
    _storedEvents.where((e) => e.isDefault).firstOrNull ??
        EventType(id: EventType.sunday, name: 'Sunday Service', teamIds: [for (final t in kTeams) t.id]),
    ..._storedEvents.where((e) => !e.isDefault),
  ];

  EventType eventType(String id) => eventTypes.where((e) => e.id == id).firstOrNull ?? eventTypes.first;

  /// The teams at one kind of event, each with only the positions used there.
  List<TeamDef> teamsFor(String eventTypeId) {
    final e = eventType(eventTypeId);
    return [
      for (final t in allTeams)
        if (e.teamIds.contains(t.id))
          if (t.positions.where((p) => p.usedAt(e.id)).toList() case final ps when ps.isNotEmpty)
            ps.length == t.positions.length ? t : t.withPositions(ps),
    ];
  }

  TeamDef teamById(String id) =>
      _teams[id] ?? TeamDef(id: id, name: _pretty(id), short: _pretty(id), groupId: id, positions: const []);

  TeamGroup groupById(String id) =>
      groups.where((g) => g.id == id).firstOrNull ?? TeamGroup(id, _pretty(id), _pretty(id));

  ({TeamDef team, PositionDef position}) positionById(String id) =>
      _positions[id] ?? (team: teamById('removed'), position: PositionDef(id, _pretty(id), custom: true));

  /// Every skill, with the Admin's roles added under "Event roles".
  late final Map<String, String> qualificationLabels = {
    ...kQualificationLabels,
    for (final r in roles) r.id: r.label,
  };

  late final Map<String, List<String>> qualificationGroups = {
    ...kQualificationGroups,
    if (roles.isNotEmpty) 'Event roles': [for (final r in roles) r.id],
  };

  String skillLabel(String key) => qualificationLabels[key] ?? _pretty(key);

  /// Every id in use, so a new team or role never takes an existing one.
  Set<String> get takenIds => {
        ..._positions.keys,
        ...qualificationLabels.keys,
        ..._teams.keys,
        for (final g in groups) g.id,
        for (final e in eventTypes) e.id,
      };

  // ---- Changes (each returns a new catalog) ----

  /// Adds or replaces an event type. Sunday Service is only stored once the
  /// Admin changes it; until then it follows the standard set-up.
  Catalog withEventType(EventType e) => Catalog(
        customTeams: customTeams,
        roles: roles,
        eventTypes: [
          for (final x in _storedEvents) x.id == e.id ? e : x,
          if (!_storedEvents.any((x) => x.id == e.id)) e,
        ],
      );

  /// Points roles made for an unsaved event type at its final id.
  Catalog withEventIdChanged(String from, String to) => Catalog(
        customTeams: customTeams,
        roles: [
          for (final r in roles) r.events?.contains(from) ?? false ? r.withEvents([for (final e in r.events!) e == from ? to : e]) : r,
        ],
        eventTypes: _storedEvents,
      );

  Catalog withTeam(CustomTeam t) => Catalog(customTeams: [...customTeams, t], roles: roles, eventTypes: _storedEvents);

  Catalog withRole(CustomRole r) => Catalog(customTeams: customTeams, roles: [...roles, r], eventTypes: _storedEvents);

  /// Takes a role off one event type. A role used at several events stays at
  /// the others; otherwise it's removed.
  Catalog withoutRole(String roleId, String eventTypeId) => Catalog(
        customTeams: customTeams,
        roles: [
          for (final r in roles)
            if (r.id != roleId)
              r
            else if (r.events != null && r.events!.length > 1)
              r.withEvents(r.events!.where((e) => e != eventTypeId).toList()),
        ],
        eventTypes: _storedEvents,
      );

  static String _pretty(String id) {
    final s = id.replaceAll('_', ' ').trim();
    return s.isEmpty ? id : s[0].toUpperCase() + s.substring(1);
  }
}

/// The catalog the app is using now. The app keeps it up to date from
/// Firestore while someone is signed in; until then it's the standard set-up.
Catalog catalog = Catalog.builtIn;

/// A Firestore-safe id from a name ("Communion Server" → "communion_server"),
/// with a number added if it's taken.
String uniqueId(String name, Set<String> taken) {
  final base = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  final root = base.isEmpty ? 'item' : base;
  var id = root;
  for (var n = 2; taken.contains(id); n++) {
    id = '${root}_$n';
  }
  return id;
}
