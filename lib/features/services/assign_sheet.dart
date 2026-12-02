import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/deps.dart';
import '../../models/assignment.dart';
import '../../models/member.dart';
import '../../models/service_event.dart';
import '../../models/team_config.dart';
import '../../scheduler/auto_scheduler.dart';
import '../roster/roster_data.dart';

/// Pick someone for one slot by hand (for sudden changes).
/// People who are blocked out or already serving that Sunday are greyed out,
/// and the best free person is suggested at the top.
Future<void> showAssignSheet(
  BuildContext context, {
  required AppUser me,
  required ServiceEvent service,
  required List<Assignment> assignments,
  required RosterData data,
  required PositionDef position,
  required int slotIndex,
}) {
  final count = service.slotCount(position, data.config);
  final label = position.slotLabel(slotIndex, count);
  final current = assignments.where((a) => a.positionId == position.id && a.slotIndex == slotIndex).firstOrNull;
  final where = <String, List<String>>{};
  for (final a in assignments) {
    where.putIfAbsent(a.memberId, () => []).add(a.label);
  }
  final scheduler = data.scheduler;
  final best = scheduler.bestFor(
    RosterInput(service, assignments),
    all: data.inputs(overrideService: service, overrideAssignments: assignments),
    positionId: position.id,
    slotIndex: slotIndex,
  );

  final options = data.members.where((m) => m.isApproved && m.canServe(position)).map((m) {
    final isCurrent = current?.memberId == m.uid;
    final blocked = scheduler.blockedOn(m.uid, service.date);
    final others = (where[m.uid] ?? const []).where((l) => !(isCurrent && l == current!.label)).toList();
    final String note;
    final Color color;
    if (isCurrent) {
      note = 'Currently assigned';
      color = SssColors.accent;
    } else if (blocked != null) {
      note = 'Blocked out${blocked.reason.isEmpty ? '' : ' · ${blocked.reason}'}';
      color = SssColors.dangerText;
    } else if (others.isNotEmpty) {
      note = 'Already on ${others.join(', ')} · one position per person';
      color = SssColors.waiting;
    } else if (best?.uid == m.uid) {
      note = 'Suggested · free and has served least';
      color = SssColors.accepted;
    } else {
      note = 'Available';
      color = SssColors.accepted;
    }
    final disabled = !isCurrent && (blocked != null || others.isNotEmpty);
    final rank = isCurrent ? -1 : (best?.uid == m.uid ? 0 : (disabled ? 2 : 1));
    return (member: m, note: note, color: color, disabled: disabled, rank: rank);
  }).toList()
    ..sort((a, b) => a.rank != b.rank ? a.rank.compareTo(b.rank) : a.member.name.compareTo(b.member.name));

  Future<void> choose(BuildContext sheet, String uid) async {
    Navigator.pop(sheet);
    await repo.assign(service: service, positionId: position.id, slotIndex: slotIndex, memberId: uid, byUid: me.uid);
    if (context.mounted) {
      final name = data.nameOf(uid);
      showMessage(context, uid == me.uid ? 'You’re on $label.' : (service.published ? 'Request sent to $name.' : '$name added · request goes out when published.'));
    }
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: SssColors.surface1,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (sheet, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
        children: [
          Text('Assign $label', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            '${positionById(position.id).team.name} · ${options.where((o) => !o.disabled).length} of ${options.length} free',
            style: TextStyle(color: SssColors.textMuted),
          ),
          const SizedBox(height: 14),
          if (best != null) ...[
            InfoCard(
              accent: true,
              padding: EdgeInsets.zero,
              // Own Material so the tap ripple shows above the card's colour.
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                  leading: Icon(Icons.auto_awesome, color: SssColors.accent),
                  title: Text('Auto-pick: ${best.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Free, and has served least · or choose below'),
                  onTap: () => choose(sheet, best.uid),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (options.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('No one is set up for this position yet. The Admin can set people up for it in People.',
                  style: TextStyle(color: SssColors.textMuted)),
            ),
          for (final o in options)
            Opacity(
              opacity: o.disabled ? 0.55 : 1,
              child: ListTile(
                leading: Initials(o.member.initials, you: o.member.uid == me.uid),
                title: Text('${o.member.name}${o.member.uid == me.uid ? ' (you)' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(o.note, style: TextStyle(color: o.color, fontSize: 12)),
                onTap: o.disabled || o.note == 'Currently assigned' ? null : () => choose(sheet, o.member.uid),
              ),
            ),
          if (current != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: SssColors.dangerText, side: BorderSide(color: SssColors.dangerBorder)),
              onPressed: () async {
                Navigator.pop(sheet);
                await repo.clearSlot(service.id, position.id, slotIndex);
                if (context.mounted) showMessage(context, 'Slot cleared.');
              },
              child: const Text('Clear this slot'),
            ),
          ],
        ],
      ),
    ),
  );
}
