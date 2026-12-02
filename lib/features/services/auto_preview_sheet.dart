import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../scheduler/auto_scheduler.dart';

class AutoPreviewSection {
  const AutoPreviewSection({required this.title, required this.plan});
  final String title;
  final ServicePlan plan;
}

/// Shows who the auto-scheduler will roster, and what it can't fill, before
/// anything is saved. Returns true if the leader taps the apply button.
/// [emptyAction] is the button text when no one can be rostered but there's
/// still something to save (new Sundays); without it the button is disabled.
Future<bool?> showAutoPreview(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<AutoPreviewSection> sections,
  required String Function(String uid) nameOf,
  String? emptyAction,
}) {
  final picks = sections.fold<int>(0, (n, s) => n + s.plan.picks.length);
  final misses = sections.fold<int>(0, (n, s) => n + s.plan.unfilled.length);
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: SssColors.surface1,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              '$subtitle · $picks to fill${misses > 0 ? ' · $misses can’t be filled' : ''}',
              style: TextStyle(color: SssColors.textMuted),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              for (final s in sections) ...[
                if (sections.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                    child: Row(children: [
                      Expanded(child: Text(s.title, style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text(
                        '${s.plan.picks.length} to add${s.plan.unfilled.isNotEmpty ? ' · ${s.plan.unfilled.length} can’t' : ''}',
                        style: TextStyle(color: SssColors.textMuted, fontSize: 12),
                      ),
                    ]),
                  ),
                for (final p in s.plan.picks)
                  _Row(
                    label: '${p.label} · ${p.teamShort}',
                    main: nameOf(p.memberId),
                    detail: p.reason,
                    detailColor: SssColors.accepted,
                  ),
                for (final u in s.plan.unfilled)
                  _Row(
                    label: '${u.label} · ${u.teamShort}',
                    main: 'Can’t fill',
                    detail: u.reason,
                    detailColor: SssColors.dangerText,
                    warning: true,
                  ),
                if (s.plan.picks.isEmpty && s.plan.unfilled.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('Already full · nothing to add', style: TextStyle(color: SssColors.textMuted)),
                  ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: SssColors.nav, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  'Rules: only people who can serve that position · never anyone blocked out · '
                  'one position per person each Sunday · whoever has served least goes first · '
                  'hardest positions are filled first. Anyone already rostered is kept.',
                  style: TextStyle(color: SssColors.textMuted, fontSize: 12, height: 1.5),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: picks == 0 && emptyAction == null ? null : () => Navigator.pop(context, true),
                  child: Text(picks == 0 && emptyAction != null ? emptyAction : 'Roster $picks'),
                ),
              ),
            ]),
          ),
        ),
      ]),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.main, required this.detail, required this.detailColor, this.warning = false});
  final String label;
  final String main;
  final String detail;
  final Color detailColor;
  final bool warning;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: warning ? Colors.transparent : SssColors.surface2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: warning ? SssColors.dangerBorder : SssColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SssColors.textMuted, letterSpacing: 0.6)),
          const SizedBox(height: 2),
          Text(main, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(detail, style: TextStyle(fontSize: 12, color: detailColor)),
        ]),
      );
}
