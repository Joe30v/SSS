import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/dates.dart';

enum RepeatUnit { week, month }

/// Dates a person can't serve. Stored at `users/{uid}/blockouts/{id}`.
/// The auto-scheduler never picks someone on a blocked-out date.
class Blockout {
  const Blockout({
    required this.id,
    required this.memberId,
    required this.start,
    required this.end,
    this.every = 0,
    this.unit = RepeatUnit.week,
    this.reason = '',
  });

  factory Blockout.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Blockout(
      id: doc.id,
      memberId: doc.reference.parent.parent!.id,
      start: d['start'] as String,
      end: d['end'] as String,
      every: (d['every'] as num?)?.toInt() ?? 0,
      unit: d['unit'] == 'month' ? RepeatUnit.month : RepeatUnit.week,
      reason: (d['reason'] as String?) ?? '',
    );
  }

  final String id;
  final String memberId;

  /// 'YYYY-MM-DD', inclusive.
  final String start;
  final String end;

  /// 0 = does not repeat. Otherwise repeats every [every] weeks or months.
  final int every;
  final RepeatUnit unit;
  final String reason;

  /// Does this blockout cover [day] ('YYYY-MM-DD')?
  bool covers(String day) {
    final d = parseDay(day);
    final s = parseDay(start);
    var e = parseDay(end);
    if (e.isBefore(s)) e = s;
    final length = e.difference(s);
    if (d.isBefore(s)) return false;
    if (every <= 0) return !d.isAfter(e);
    if (unit == RepeatUnit.month) {
      for (var k = 0; k < 120; k += every) {
        final from = DateTime.utc(s.year, s.month + k, s.day);
        if (from.isAfter(d)) return false;
        if (!d.isAfter(from.add(length))) return true;
      }
      return false;
    }
    final periodDays = every * 7;
    final offset = d.difference(s).inDays % periodDays;
    return offset <= length.inDays;
  }

  String get repeatLabel {
    if (every <= 0) return 'Does not repeat';
    final u = unit == RepeatUnit.month ? 'month' : 'week';
    return every == 1 ? 'Every $u' : 'Every $every ${u}s';
  }

  String get rangeLabel => start == end ? formatLong(start) : '${formatLong(start)} – ${formatLong(end)}';

  Map<String, dynamic> toMap() => {
        'start': start,
        'end': end,
        'every': every,
        'unit': unit.name,
        'reason': reason,
      };
}
