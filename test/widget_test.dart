// Kept as widget_test.dart so `flutter create .` doesn't add its counter-app
// test (which wouldn't compile against this project).
import 'package:flutter_test/flutter_test.dart';
import 'package:sss/core/dates.dart';
import 'package:sss/models/team_config.dart';

void main() {
  test('day keys round-trip and format', () {
    expect(dayKey(parseDay('2026-11-15')), '2026-11-15');
    expect(formatLong('2026-11-15'), 'Sun, 15 Nov 2026');
    expect(formatShort('2026-12-06'), '6 Dec');
  });

  test('next Sunday', () {
    expect(nextSundayOnOrAfter(DateTime(2026, 11, 27)), '2026-11-29'); // Friday → Sunday
    expect(nextSundayOnOrAfter(DateTime(2026, 11, 29)), '2026-11-29'); // already Sunday
  });

  test('slot labels', () {
    final fl = positionById('fl').position;
    expect(fl.slotLabel(2, 3), 'FL3');
    final sound = positionById('sound').position;
    expect(sound.slotLabel(0, 1), 'Sound');
    expect(sound.slotLabel(1, 2), 'Sound 2');
    expect(positionById('usher').position.slotLabel(0, 5), 'Usher 1');
  });

  test('team sizes match the church set-up', () {
    final config = TeamConfig.fromMap({
      'limits': {
        'usher': {'min': 6, 'max': 12},
      },
    });
    expect(config.limitsFor(positionById('usher').position).min, 6);
    expect(config.limitsFor(positionById('sound').position).max, 4);
    expect(config.limitsFor(positionById('lcd').position).max, 4);
    expect(config.limitsFor(positionById('runner').position).max, 2);
    expect(config.limitsFor(positionById('lighting').position).max, 2);
  });
}
