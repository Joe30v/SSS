import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sss/core/appearance.dart';

void main() {
  test('light from 7 am to 7 pm, dark from 7 pm to 7 am', () {
    expect(brightnessAt(DateTime(2026, 12, 1, 6, 59)), Brightness.dark);
    expect(brightnessAt(DateTime(2026, 12, 1, 7)), Brightness.light);
    expect(brightnessAt(DateTime(2026, 12, 1, 18, 59)), Brightness.light);
    expect(brightnessAt(DateTime(2026, 12, 1, 19)), Brightness.dark);
  });

  test('the next switch is the next 7 am or 7 pm', () {
    expect(nextSwitchAfter(DateTime(2026, 12, 1, 14)), DateTime(2026, 12, 1, 19));
    expect(nextSwitchAfter(DateTime(2026, 12, 1, 3)), DateTime(2026, 12, 1, 7));
    expect(nextSwitchAfter(DateTime(2026, 12, 31, 21)), DateTime(2027, 1, 1, 7));
  });

  test('the choice is remembered on the phone; Auto if nothing was saved', () async {
    SharedPreferences.setMockInitialValues({'appearance': 'dark'});
    final a = AppearanceSettings()..now = () => DateTime(2026, 12, 1, 12);
    await a.load();
    expect(a.choice, Appearance.dark);
    expect(a.brightness, Brightness.dark, reason: 'Dark even at noon');

    SharedPreferences.setMockInitialValues({});
    await a.load();
    expect(a.choice, Appearance.auto);
    expect(a.brightness, Brightness.light);
    expect(a.explanation, 'Light from 7 am, dark from 7 pm, by your phone’s clock. Light until 7 pm.');
  });
}
