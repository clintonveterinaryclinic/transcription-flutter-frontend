import 'package:material_ui/material_ui.dart';

import '../audio/audio_player.dart';
import '../session.dart';
import 'admin/fragment.dart';
import 'admin/microphones/microphone_admin.dart';
import 'admin/rooms/room_admin.dart';
import 'admin/user_admin.dart';
import 'admin/webhooks/webhook_admin.dart';
import 'analysis/analyses.dart';
import 'api_keys/api_keys.dart';
import 'chat/chats.dart';
import 'chat/fragment.dart';
import 'my_details.dart';
import 'profile/fragment.dart';
import 'rooms/fragment.dart';
import 'sessions/sessions.dart';
import 'transcription/fragment.dart';
import 'transcription/recorder.dart';
import 'trees/trees.dart';

enum _Menu {
  rooms('Rooms', Icons.meeting_room),
  transcriptions('Transcriptions', Icons.edit_note),
  chats('Chats', Icons.chat),
  profile('Profile', Icons.person),
  admin('Admin', Icons.admin_panel_settings);

  const _Menu(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// What you see once you're logged in: a fragment, and the bar to pick one
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.session,
    this.makePlayer = SpeakerPlayer.new,
  });

  final Session session;

  /// For listening to a microphone. Tests use a fake one.
  final AudioPlayer Function() makePlayer;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final _me = MyDetails(widget.session);
  late final _userAdmin = UserAdmin(widget.session);
  late final _roomAdmin = RoomAdmin(widget.session);
  late final _webhookAdmin = WebhookAdmin(widget.session);
  late final _myApiKeys = ApiKeys.mine(widget.session);
  late final _allApiKeys = ApiKeys.everyone(widget.session);
  late final _mySessions = MySessions(widget.session);
  late final _sessionAdmin = SessionAdmin(widget.session);
  late final _recorder = Recorder(widget.session);
  late final _chats = Chats(widget.session, _me);
  late final _analyses = Analyses(widget.session, Trees(widget.session, _me));
  late final _microphoneAdmin = MicrophoneAdmin(widget.session);

  _Menu _selected = _Menu.rooms;

  /// Before the last change of the details
  bool _wasStaff = false;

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
  void _closeOthers({bool exceptTrees = false}) => Navigator.of(context)
      .popUntil(
        (route) =>
            route.isFirst ||
            exceptTrees && route.settings.name == Trees.routeName,
      );

  void _onSessionChanged() {
    if (!widget.session.isLoggedIn) _closeOthers();
  }

  void _onDetailsChanged() {
    setState(() {
      if (_selected == _Menu.admin && !_me.isAdmin) {
        // Not an admin anymore
        _closeOthers();
        _selected = _Menu.rooms;
      }
      // They may be reading a transcription. Everyone can see trees, and closing one
      // would lose what they typed.
      if (_wasStaff && !_me.isStaff) _closeOthers(exceptTrees: true);
      _wasStaff = _me.isStaff;
    });
  }

  Widget _fragment(_Menu menu) => switch (menu) {
    _Menu.rooms ||
    _Menu.transcriptions ||
    _Menu.chats when !_me.isStaff => Center(
      child: _me.user == null
          ? const CircularProgressIndicator()
          : const Text('Only staff, doctors, and admins can see this'),
    ),
    // Stays up to date while another one is open, so it's there right away
    _Menu.rooms => RoomsFragment(
      admin: _roomAdmin,
      recorder: _recorder,
      chats: _chats,
      analyses: _analyses,
    ),
    _Menu.transcriptions => TranscriptionsFragment(
      recorder: _recorder,
      chats: _chats,
      analyses: _analyses,
      isOpen: _selected == _Menu.transcriptions,
    ),
    _Menu.chats => ChatsFragment(
      chats: _chats,
      isOpen: _selected == _Menu.chats,
    ),
    _Menu.profile => ProfileFragment(
      session: widget.session,
      me: _me,
      apiKeys: _myApiKeys,
      sessions: _mySessions,
      isOpen: _selected == _Menu.profile,
    ),
    // Only while it's open. The server doesn't send changes to other users, so
    // get them again every time, and nobody should keep listening to a microphone.
    _Menu.admin =>
      _selected == _Menu.admin
          ? AdminFragment(
              session: widget.session,
              me: _me,
              userAdmin: _userAdmin,
              roomAdmin: _roomAdmin,
              webhookAdmin: _webhookAdmin,
              apiKeys: _allApiKeys,
              sessionAdmin: _sessionAdmin,
              microphoneAdmin: _microphoneAdmin,
              makePlayer: widget.makePlayer,
            )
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
