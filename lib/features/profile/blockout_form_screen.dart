import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/blockout.dart';

/// Add dates you can't serve. Leaders see a warning and the auto-scheduler
/// skips you on these dates.
class BlockoutFormScreen extends StatefulWidget {
  const BlockoutFormScreen({super.key, required this.uid});
  final String uid;

  @override
  State<BlockoutFormScreen> createState() => _BlockoutFormScreenState();
}

class _BlockoutFormScreenState extends State<BlockoutFormScreen> {
  late String _start = todayKey();
  late String _end = todayKey();
  String _repeat = 'none'; // none, w1, w2, w3, w4, m1
  final _reason = TextEditingController();
  bool _saving = false;

  static const _repeats = {
    'none': 'Does not repeat',
    'w1': 'Every week',
    'w2': 'Every 2 weeks',
    'w3': 'Every 3 weeks',
    'w4': 'Every 4 weeks',
    'm1': 'Every month',
  };

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool start}) async {
    final initial = parseDay(start ? _start : _end);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (picked == null) return;
    setState(() {
      final key = dayKey(picked);
      if (start) {
        _start = key;
        if (_end.compareTo(_start) < 0) _end = _start;
      } else {
        _end = key;
      }
    });
  }

  Future<void> _save() async {
    if (_end.compareTo(_start) < 0) {
      showMessage(context, 'End date must be on or after the start date.');
      return;
    }
    setState(() => _saving = true);
    final every = _repeat == 'none' ? 0 : int.parse(_repeat.substring(1));
    final unit = _repeat.startsWith('m') ? RepeatUnit.month : RepeatUnit.week;
    try {
      await repo.addBlockout(
        widget.uid,
        Blockout(id: '', memberId: widget.uid, start: _start, end: _end, every: every, unit: unit, reason: _reason.text.trim()),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showMessage(context, 'Couldn’t save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('New blockout'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SectionLabel('Date'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                ListTile(title: const Text('Starts'), trailing: Text(formatLong(_start)), onTap: () => _pick(start: true)),
                const Divider(height: 1),
                ListTile(title: const Text('Ends'), trailing: Text(formatLong(_end)), onTap: () => _pick(start: false)),
              ]),
            ),
            const SizedBox(height: 20),
            const SectionLabel('Repeat'),
            DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _repeat,
              items: [for (final e in _repeats.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _repeat = v ?? 'none'),
            ),
            const SizedBox(height: 20),
            const SectionLabel('Reason (optional)'),
            TextField(controller: _reason, decoration: const InputDecoration(hintText: 'e.g. Family holiday')),
            const SizedBox(height: 16),
            const Text(
              'Leaders see a warning if they try to roster you on these dates, and the auto-scheduler skips you.',
              style: TextStyle(color: SssColors.textMuted, fontSize: 13, height: 1.5),
            ),
          ],
        ),
      );
}
