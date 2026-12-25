import 'package:material_ui/material_ui.dart';

import '../session.dart';
import 'admin/user_admin.dart';
import 'my_details.dart';
import 'profile/fragment.dart';
import 'transcription/fragment.dart';
import 'users/search.dart';

enum _Menu {
  transcription('Transcription', Icons.edit_note),
  profile('Profile', Icons.person),
  admin('Admin', Icons.admin_panel_settings);

  const _Menu(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// What you see once you're logged in: a fragment, and the bar to pick one
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.session});

  final Session session;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final _me = MyDetails(widget.session);
  late final _userAdmin = UserAdmin(widget.session);

  _Menu _selected = _Menu.transcription;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    _me.addListener(_onDetailsChanged);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    _me.dispose();
    super.dispose();
  }

  /// Closes the dialogs and pages on top of this one. They would stay open over
  /// the login page.
  void _closeOthers() =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  void _onSessionChanged() {
    if (!widget.session.isLoggedIn) _closeOthers();
  }

  void _onDetailsChanged() {
    setState(() {
      if (_selected == _Menu.admin && !_me.isAdmin) {
        // Not an admin anymore
        _closeOthers();
        _selected = _Menu.transcription;
      }
    });
  }

  Widget _fragment(_Menu menu) => switch (menu) {
    _Menu.transcription => const TranscriptionFragment(),
    _Menu.profile => ProfileFragment(session: widget.session, me: _me),
    // The server doesn't send changes to other users, so get them again every
    // time it's opened
    _Menu.admin =>
      _selected == _Menu.admin
          ? UserSearch(session: widget.session, me: _me, userAdmin: _userAdmin)
          : const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    // The server checks this too, for every request
    final menus = [
      for (final menu in _Menu.values)
        if (menu != _Menu.admin || _me.isAdmin) menu,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(_selected.label)),
      // Keeps the state of the fragments that aren't selected
      body: IndexedStack(
        index: menus.indexOf(_selected),
        sizing: StackFit.expand,
        children: [for (final menu in menus) _fragment(menu)],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: menus.indexOf(_selected),
        onDestinationSelected: (index) =>
            setState(() => _selected = menus[index]),
        destinations: [
          for (final menu in menus)
            NavigationDestination(icon: Icon(menu.icon), label: menu.label),
        ],
      ),
    );
  }
}
