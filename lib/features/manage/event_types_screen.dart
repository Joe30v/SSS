import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/member.dart';
import '../../models/team_config.dart';

/// Admin: the kinds of event (Sunday Service, Christmas Service, Youth Night…)
/// and the teams and roles each one needs.
class EventTypesScreen extends StatefulWidget {
  const EventTypesScreen({super.key});

  @override
  State<EventTypesScreen> createState() => _EventTypesScreenState();
}

class _EventTypesScreenState extends State<EventTypesScreen> {
  late final List<Stream<Object?>> _streams = [repo.watchCatalog()];

  void _open(Catalog c, String? id) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => EventTypeScreen(catalog: c, eventTypeId: id)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Event types')),
        body: StreamsBuilder(
          streams: _streams,
          builder: (context, v) {
            final c = v[0] as Catalog;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Text(
                  'Each kind of event has its own teams and roles. Sunday Service is the default. '
                  'Add roles like Choir or Communion Server for special events.',
                  style: TextStyle(color: SssColors.textMuted, height: 1.4),
                ),
                const SizedBox(height: 16),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (final e in c.eventTypes) _row(c, e),
                  ]),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _open(c, null),
                    icon: const Icon(Icons.add),
                    label: const Text('New event type'),
                  ),
                ),
              ],
            );
          },
        ),
      );

  Widget _row(Catalog c, EventType e) {
    final teams = c.teamsFor(e.id);
    final positions = teams.fold<int>(0, (n, t) => n + t.positions.length);
    final extra = [for (final t in teams) ...t.positions.where((p) => p.custom).map((p) => p.label)];
    return ListTile(
      shape: Border(bottom: BorderSide(color: SssColors.border)),
      title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        '${teams.length} teams · $positions positions${e.isDefault ? ' · the standard set' : ''}'
        '${extra.isEmpty ? '' : '\nExtra roles: ${extra.join(', ')}'}',
      ),
      isThreeLine: extra.isNotEmpty,
      trailing: Icon(Icons.chevron_right, color: SssColors.textMuted),
      onTap: () => _open(c, e.id),
    );
  }
}

/// Admin: one event type's name, which teams serve at it, and the extra roles
/// it needs. Nothing is saved until "Save".
class EventTypeScreen extends StatefulWidget {
  const EventTypeScreen({super.key, required this.catalog, this.eventTypeId});
  final Catalog catalog;

  /// Null for a new event type.
  final String? eventTypeId;

  @override
  State<EventTypeScreen> createState() => _EventTypeScreenState();
}

class _EventTypeScreenState extends State<EventTypeScreen> {
  late Catalog _draft = widget.catalog;
  late final bool _isNew = widget.eventTypeId == null;

  /// A new event type gets its real id from its name when it's saved.
  late final String _id = widget.eventTypeId ?? uniqueId('new_event', widget.catalog.takenIds);
  late final EventType? _existing = _isNew ? null : widget.catalog.eventType(_id);
  late final _name = TextEditingController(text: _existing?.name ?? '');
  late final Set<String> _teamIds = {...?_existing?.teamIds, if (_isNew) ...['band', 'vocal', 'sound', 'lcd']};

  /// People picked to serve the new roles: uid → role ids.
  final Map<String, Set<String>> _grants = {};
  late final List<Stream<Object?>> _streams = [repo.watchMembers()];
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _eventName => _name.text.trim().isEmpty ? 'this event' : _name.text.trim();

  /// Every team with at least one position at this event.
  List<TeamDef> get _teams => [
        for (final t in _draft.allTeams)
          if (t.positions.where((p) => p.usedAt(_id)).toList() case final ps when ps.isNotEmpty) t.withPositions(ps),
      ];

  Future<void> _addRole(List<AppUser> people) async {
    final result = await showModalBottomSheet<_NewRole>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SssColors.surface1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _AddRoleSheet(
        catalog: _draft,
        eventTypeId: _id,
        eventName: _eventName,
        isDefault: _existing?.isDefault ?? false,
        teams: [for (final t in _teams) if (_teamIds.contains(t.id)) t],
        people: people,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.newTeam != null) {
        _draft = _draft.withTeam(result.newTeam!);
        _teamIds.add(result.newTeam!.id);
      }
      _draft = _draft.withRole(result.role);
      for (final uid in result.who) {
        _grants.putIfAbsent(uid, () => {}).add(result.role.id);
      }
      _error = null;
    });
    showMessage(context, '${result.role.label} added · ${result.who.length} can serve. Save to keep it.');
  }

  void _removeRole(PositionDef p) => setState(() {
        _draft = _draft.withoutRole(p.id, _id);
        for (final g in _grants.values) {
          g.remove(p.id);
        }
      });

  Future<void> _save() async {
    final name = _name.text.trim();
    final teamsOn = _teams.where((t) => _teamIds.contains(t.id)).map((t) => t.id).toList();
    final clash = _draft.eventTypes.any((e) => e.id != _id && e.name.toLowerCase() == name.toLowerCase());
    final error = name.isEmpty
        ? 'Give this event type a name.'
        : clash
            ? 'There is already an event type called $name.'
            : teamsOn.isEmpty
                ? 'Turn on at least one team.'
                : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    var c = _draft;
    var id = _id;
    if (_isNew) {
      id = uniqueId(name, c.takenIds);
      c = c.withEventIdChanged(_id, id);
    }
    c = c.withEventType(EventType(id: id, name: name, teamIds: teamsOn));
    setState(() => _saving = true);
    try {
      await repo.saveCatalog(c, grants: _grants);
      if (!mounted) return;
      showMessage(context, _isNew ? '$name created.' : '$name saved.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showMessage(context, 'Couldn’t save: $e');
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_isNew ? 'New event type' : 'Event type')),
        body: StreamsBuilder(
          streams: _streams,
          builder: (context, v) {
            final people = (v[0] as List<AppUser>).where((m) => m.isApproved).toList();
            final teams = _teams;
            final roles = [
              for (final t in teams)
                if (_teamIds.contains(t.id))
                  for (final p in t.positions)
                    if (p.custom) (team: t, position: p),
            ];
            int canServe(String roleId) =>
                people.where((m) => m.positions.contains(roleId) || (_grants[m.uid]?.contains(roleId) ?? false)).length;

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Event name', hintText: 'e.g. Christmas Service'),
                  onChanged: (_) => setState(() => _error = null),
                ),
                if (_existing?.isDefault ?? false)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('The default · every new Sunday uses these teams.',
                        style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
                  ),
                const SizedBox(height: 24),
                SectionLabel('Teams at this event · ${teams.where((t) => _teamIds.contains(t.id)).length} of ${teams.length} on'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (final t in teams)
                      SwitchListTile(
                        shape: Border(bottom: BorderSide(color: SssColors.border)),
                        title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(t.positions.map((p) => p.label).join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
                        value: _teamIds.contains(t.id),
                        onChanged: (on) => setState(() {
                          on ? _teamIds.add(t.id) : _teamIds.remove(t.id);
                          _error = null;
                        }),
                      ),
                  ]),
                ),
                const SizedBox(height: 24),
                SectionLabel('Roles added for this event${roles.isEmpty ? '' : ' · ${roles.length}'}'),
                if (roles.isEmpty)
                  InfoCard(
                    child: Text('No extra roles yet. Add one for something only this event needs, like Choir or Communion Server.',
                        style: TextStyle(color: SssColors.textMuted)),
                  )
                else
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [
                      for (final r in roles)
                        ListTile(
                          shape: Border(bottom: BorderSide(color: SssColors.border)),
                          title: Text(r.position.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '${r.team.name} · ${_people(r.position.min, r.position.max)} · '
                            '${canServe(r.position.id) == 0 ? 'no one set up yet' : '${canServe(r.position.id)} can serve'}',
                            style: TextStyle(color: canServe(r.position.id) == 0 ? SssColors.waiting : SssColors.textMuted),
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove ${r.position.label}',
                            icon: Icon(Icons.delete_outline, color: SssColors.dangerText),
                            onPressed: () => _removeRole(r.position),
                          ),
                        ),
                    ]),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(onPressed: () => _addRole(people), icon: const Icon(Icons.add), label: const Text('Add a role')),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!, style: TextStyle(color: SssColors.dangerText)),
                  ),
              ],
            );
          },
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton(onPressed: _saving ? null : _save, child: Text(_isNew ? 'Create event type' : 'Save')),
          ),
        ),
      );
}

String _people(int min, int max) =>
    min == max ? '$min ${min == 1 ? 'person' : 'people'}' : '$min–$max people';

class _NewRole {
  const _NewRole(this.role, this.newTeam, this.who);
  final CustomRole role;
  final CustomTeam? newTeam;
  final Set<String> who;
}

/// Name a role, pick its team (or a new one), how many people, and who can serve.
class _AddRoleSheet extends StatefulWidget {
  const _AddRoleSheet({
    required this.catalog,
    required this.eventTypeId,
    required this.eventName,
    required this.isDefault,
    required this.teams,
    required this.people,
  });
  final Catalog catalog;
  final String eventTypeId;
  final String eventName;
  final bool isDefault;
  final List<TeamDef> teams;
  final List<AppUser> people;

  @override
  State<_AddRoleSheet> createState() => _AddRoleSheetState();
}

class _AddRoleSheetState extends State<_AddRoleSheet> {
  static const _newTeam = '__new';
  static const _most = 30;
  final _name = TextEditingController();
  final _teamName = TextEditingController();
  late String _team = widget.teams.isEmpty ? _newTeam : widget.teams.first.id;
  int _min = 1, _max = 1;
  final Set<String> _who = {};
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _teamName.dispose();
    super.dispose();
  }

  TeamDef? get _picked => widget.teams.where((t) => t.id == _team).firstOrNull;

  /// "At most" never drops below "At least".
  void _raiseMin() => setState(() {
        _min++;
        if (_max < _min) _max = _min;
      });

  String get _scope {
    final team = _picked;
    if (team == null) return 'A new team, only at ${widget.eventName}.';
    if (team.custom) return 'Part of the ${team.name} team.';
    if (widget.isDefault) return 'Added to every Sunday Service.';
    return 'Only at ${widget.eventName}. Sunday Service is not changed.';
  }

  void _add() {
    final name = _name.text.trim();
    final team = _picked;
    final teamName = _teamName.text.trim();
    final duplicate = team != null && team.positions.any((p) => p.label.toLowerCase() == name.toLowerCase());
    final error = name.isEmpty
        ? 'Give the role a name, e.g. Communion Server.'
        : team == null && teamName.isEmpty
            ? 'Name the new team, or pick one above.'
            : duplicate
                ? '${team.name} already has $name.'
                : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final taken = widget.catalog.takenIds;
    final roleId = uniqueId(name, taken);
    final newTeam = team == null ? CustomTeam(id: uniqueId(teamName, {...taken, roleId}), name: teamName) : null;
    final role = CustomRole(
      id: roleId,
      label: name,
      teamId: team?.id ?? newTeam!.id,
      min: _min,
      max: _max,
      // On a standard team it only appears at this event; a new team's roles go wherever the team does.
      events: team != null && !team.custom ? [widget.eventTypeId] : null,
    );
    Navigator.pop(context, _NewRole(role, newTeam, _who));
  }

  Widget _stepper(String label, int value, VoidCallback? down, VoidCallback? up) => Expanded(
        child: Column(children: [
          Text(label, style: TextStyle(color: SssColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(tooltip: 'Fewer · $label', onPressed: down, icon: const Icon(Icons.remove_circle_outline)),
            SizedBox(
              width: 32,
              child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            IconButton(
              tooltip: 'More · $label',
              onPressed: up,
              color: SssColors.accent,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: EdgeInsets.fromLTRB(20, 18, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
          children: [
            const Text('Add a role', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text('For ${widget.eventName}', style: TextStyle(color: SssColors.textMuted)),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Role name', hintText: 'e.g. Communion Server'),
            ),
            const SizedBox(height: 20),
            const SectionLabel('Team'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in widget.teams)
                ChoiceChip(label: Text(t.short), selected: _team == t.id, onSelected: (_) => setState(() => _team = t.id)),
              ChoiceChip(label: const Text('+ New team'), selected: _team == _newTeam, onSelected: (_) => setState(() => _team = _newTeam)),
            ]),
            if (_team == _newTeam) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _teamName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'New team name', hintText: 'e.g. Choir'),
              ),
            ],
            const SizedBox(height: 8),
            Text(_scope, style: TextStyle(color: SssColors.textMuted, fontSize: 13)),
            const SizedBox(height: 20),
            const SectionLabel('People needed'),
            Row(children: [
              _stepper('At least', _min, _min > 1 ? () => setState(() => _min--) : null, _min < _most ? _raiseMin : null),
              _stepper('At most', _max, _max > _min ? () => setState(() => _max--) : null,
                  _max < _most ? () => setState(() => _max++) : null),
            ]),
            const SizedBox(height: 20),
            SectionLabel('Who can serve · ${_who.length} chosen'),
            if (widget.people.isEmpty)
              Text('No one is approved yet. You can choose people later in People.',
                  style: TextStyle(color: SssColors.textMuted, fontSize: 13))
            else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in widget.people)
                  FilterChip(
                    label: Text(m.name),
                    selected: _who.contains(m.uid),
                    onSelected: (on) => setState(() => on ? _who.add(m.uid) : _who.remove(m.uid)),
                  ),
              ]),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(_error!, style: TextStyle(color: SssColors.dangerText)),
              ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _add, child: const Text('Add role')),
          ],
        ),
      );
}
