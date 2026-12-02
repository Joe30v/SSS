import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/catalog.dart';
import '../../models/service_event.dart';
import '../manage/event_types_screen.dart';

/// Admin: add a Sunday or another kind of event on a date, as a draft.
/// Returns the new service's id, or null if nothing was added.
Future<String?> showAddEventSheet(BuildContext context, {required List<ServiceEvent> services}) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SssColors.surface1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _AddEventSheet(services: services),
    );

class _AddEventSheet extends StatefulWidget {
  const _AddEventSheet({required this.services});
  final List<ServiceEvent> services;

  @override
  State<_AddEventSheet> createState() => _AddEventSheetState();
}

class _AddEventSheetState extends State<_AddEventSheet> {
  String _type = EventType.sunday;

  /// Starts on the Sunday after the last one planned.
  late String _date = () {
    final sundays = widget.services.where((s) => s.isSunday).map((s) => s.date).toList()..sort();
    return sundays.isEmpty
        ? nextSundayOnOrAfter(DateTime.now())
        : nextSundayOnOrAfter(parseDay(sundays.last).add(const Duration(days: 1)));
  }();
  String? _error;
  bool _saving = false;

  Future<void> _pickDate() async {
    final today = parseDay(todayKey());
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDay(_date),
      firstDate: today,
      lastDate: today.add(const Duration(days: 730)),
    );
    if (picked == null) return;
    setState(() {
      _date = dayKey(picked);
      _error = null;
    });
  }

  Future<void> _create() async {
    final type = catalog.eventType(_type);
    final id = ServiceEvent.idFor(_date, type.id);
    if (_date.compareTo(todayKey()) < 0) {
      setState(() => _error = 'Pick today or a later date.');
      return;
    }
    if (widget.services.any((s) => s.id == id)) {
      setState(() => _error = 'There is already a ${type.name} on ${formatShort(_date)}.');
      return;
    }
    setState(() => _saving = true);
    try {
      await repo.createService(_date, type: type);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Couldn’t add it: $e';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final types = catalog.eventTypes;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        children: [
          const Text('Add a Sunday or event', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text('Pick the kind of event and a date. It starts as a draft.', style: TextStyle(color: SssColors.textMuted)),
          const SizedBox(height: 18),
          const SectionLabel('Kind of event'),
          for (final e in types)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: _type == e.id ? SssColors.accent : SssColors.border),
                ),
                tileColor: _type == e.id ? SssColors.accentSurface : SssColors.nav,
                leading: Icon(_type == e.id ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: _type == e.id ? SssColors.accent : SssColors.textMuted),
                title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${catalog.teamsFor(e.id).length} teams'),
                selected: _type == e.id,
                onTap: () => setState(() {
                  _type = e.id;
                  _error = null;
                }),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EventTypesScreen()));
              },
              child: const Text('Manage event types'),
            ),
          ),
          const SizedBox(height: 8),
          const SectionLabel('Date'),
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: SssColors.border)),
            tileColor: SssColors.nav,
            leading: Icon(Icons.event, color: SssColors.accent),
            title: Text(formatLong(_date), style: const TextStyle(fontWeight: FontWeight.w600)),
            trailing: Text('Change', style: TextStyle(color: SssColors.accent)),
            onTap: _pickDate,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: SssColors.dangerText)),
            ),
          const SizedBox(height: 20),
          FilledButton(onPressed: _saving ? null : _create, child: const Text('Add as a draft')),
        ],
      ),
    );
  }
}
