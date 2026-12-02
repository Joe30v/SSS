import 'package:flutter/material.dart';

import '../../data/deps.dart';
import '../../models/member.dart';
import '../manage/people_screen.dart';
import '../profile/profile_screen.dart';
import '../requests/requests_screen.dart';
import '../schedule/schedule_screen.dart';
import '../services/services_screen.dart';
import '../team/my_team_screen.dart';

/// Bottom navigation. Admin gets People, a Team Lead gets Team, members neither.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.me});
  final AppUser me;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Admin only: how many sign-ups are waiting, shown as a badge on People.
  Stream<int>? _waiting;

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    _waiting = me.isAdmin ? (_waiting ?? repo.watchMembers().map((all) => all.where((m) => !m.isApproved).length)) : null;
    return StreamBuilder<int>(
      stream: _waiting,
      builder: (context, snap) => _scaffold(me, snap.data ?? 0),
    );
  }

  Widget _scaffold(AppUser me, int waiting) {
    Widget people(IconData icon) => Badge(isLabelVisible: waiting > 0, label: Text('$waiting'), child: Icon(icon));
    final tabs = <(NavigationDestination, Widget)>[
      (const NavigationDestination(icon: Icon(Icons.event_available_outlined), selectedIcon: Icon(Icons.event_available), label: 'Schedule'), ScheduleScreen(me: me)),
      (const NavigationDestination(icon: Icon(Icons.view_list_outlined), selectedIcon: Icon(Icons.view_list), label: 'Services'), ServicesScreen(me: me)),
      (const NavigationDestination(icon: Icon(Icons.inbox_outlined), selectedIcon: Icon(Icons.inbox), label: 'Requests'), RequestsScreen(me: me)),
      if (me.isAdmin)
        (NavigationDestination(icon: people(Icons.people_outline), selectedIcon: people(Icons.people), label: 'People'), PeopleScreen(me: me)),
      if (me.isLead)
        (const NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Team'), MyTeamScreen(me: me)),
      (const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'), ProfileScreen(me: me)),
    ];
    final index = _index.clamp(0, tabs.length - 1);
    return Scaffold(
      // Re-create the screen (and its Firestore streams) if the role changes.
      body: SafeArea(
        child: KeyedSubtree(
          key: ValueKey('${me.role.name}|${me.leads.join(',')}|$index'),
          child: tabs[index].$2,
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [for (final t in tabs) t.$1],
      ),
    );
  }
}
