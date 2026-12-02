import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Profile → Appearance: follow the time of day, or always light / dark.
enum Appearance { auto, light, dark }

/// Light from 7 am to 7 pm, dark from 7 pm to 7 am, by the phone's clock.
const kDayFrom = 7;
const kNightFrom = 19;

Brightness brightnessAt(DateTime t) => t.hour >= kDayFrom && t.hour < kNightFrom ? Brightness.light : Brightness.dark;

/// The next 7 am or 7 pm after [t], when Auto changes the look.
DateTime nextSwitchAfter(DateTime t) {
  final hour = brightnessAt(t) == Brightness.light ? kNightFrom : kDayFrom;
  final today = DateTime(t.year, t.month, t.day, hour);
  return today.isAfter(t) ? today : DateTime(t.year, t.month, t.day + 1, hour);
}

/// "7 am", "7 pm"
String clockLabel(int hour) => '${hour % 12 == 0 ? 12 : hour % 12} ${hour < 12 ? 'am' : 'pm'}';

/// The person's Appearance choice, kept on this phone.
class AppearanceSettings extends ChangeNotifier {
  static const _key = 'appearance';

  Appearance _choice = Appearance.auto;
  Appearance get choice => _choice;

  /// The clock Auto follows. Tests set their own time.
  DateTime Function() now = DateTime.now;

  Brightness get brightness => switch (_choice) {
        Appearance.auto => brightnessAt(now()),
        Appearance.light => Brightness.light,
        Appearance.dark => Brightness.dark,
      };

  /// Reads the saved choice. If it can't be read, Auto is used.
  Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      _choice = Appearance.values.firstWhere((a) => a.name == saved, orElse: () => Appearance.auto);
    } catch (_) {
      _choice = Appearance.auto;
    }
    notifyListeners();
  }

  Future<void> choose(Appearance a) async {
    _choice = a;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setString(_key, a.name);
    } catch (_) {
      // Still applied for now; it just won't be remembered next time.
    }
  }

  /// The line under the Appearance buttons in Profile.
  String get explanation {
    if (_choice != Appearance.auto) {
      return 'Always ${_choice.name}. Choose Auto to switch with the time of day.';
    }
    final light = brightness == Brightness.light;
    return 'Light from ${clockLabel(kDayFrom)}, dark from ${clockLabel(kNightFrom)}, by your phone’s clock. '
        '${light ? 'Light' : 'Dark'} until ${clockLabel(light ? kNightFrom : kDayFrom)}.';
  }
}

/// The app's Appearance setting (set up in main.dart).
final appearance = AppearanceSettings();
