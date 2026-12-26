import 'package:material_ui/material_ui.dart';

import '../../audio/audio_player.dart';
import '../../session.dart';
import '../my_details.dart';
import '../users/search.dart';
import 'microphones/microphone_admin.dart';
import 'microphones/section.dart';
import 'rooms/room_admin.dart';
import 'rooms/section.dart';
import 'user_admin.dart';
import 'webhooks/section.dart';
import 'webhooks/webhook_admin.dart';

/// Tabs for everything that admins can manage
class AdminFragment extends StatefulWidget {
  const AdminFragment({
    super.key,
    required this.session,
    required this.me,
    required this.userAdmin,
    required this.roomAdmin,
    required this.microphoneAdmin,
    required this.webhookAdmin,
    required this.makePlayer,
  });

  final Session session;
  final MyDetails me;
  final UserAdmin userAdmin;
  final RoomAdmin roomAdmin;
  final MicrophoneAdmin microphoneAdmin;
  final WebhookAdmin webhookAdmin;
  final AudioPlayer Function() makePlayer;

  @override
  State<AdminFragment> createState() => _AdminFragmentState();
}

class _AdminFragmentState extends State<AdminFragment>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 4, vsync: this)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          // So the names fit on a phone
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: const [
            Tab(text: 'Users'),
            Tab(text: 'Rooms'),
            Tab(text: 'Microphones'),
            Tab(text: 'Webhooks'),
          ],
        ),
        // Not a TabBarView, that keeps the other tab until its animation is done.
        // Listening has to stop right away.
        Expanded(
          child: switch (_tabs.index) {
            0 => UserSearch(
              session: widget.session,
              me: widget.me,
              userAdmin: widget.userAdmin,
            ),
            1 => RoomsSection(
              admin: widget.roomAdmin,
              microphoneAdmin: widget.microphoneAdmin,
            ),
            2 => MicrophonesSection(
              admin: widget.microphoneAdmin,
              makePlayer: widget.makePlayer,
            ),
            _ => WebhooksSection(
              admin: widget.webhookAdmin,
              roomAdmin: widget.roomAdmin,
            ),
          },
        ),
      ],
    );
  }
}
