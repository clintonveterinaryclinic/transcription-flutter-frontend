import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/user/v1/types.pb.dart' show User;
import '../admin/user_admin.dart';
import '../admin/user_controls.dart';
import '../my_details.dart';
import 'user_details.dart';

/// Shows any user. Admins can also manage them here.
class UserPage extends StatefulWidget {
  const UserPage({
    super.key,
    required this.user,
    required this.me,
    required this.userAdmin,
  });

  final User user;

  /// Who is looking at the page
  final MyDetails me;

  /// Only used if [me] is an admin
  final UserAdmin userAdmin;

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  late User _user = widget.user;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('User')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: ListenableBuilder(
              listenable: widget.me,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  UserDetails(
                    user: _user,
                    // Admins have a control for them
                    showPrivileges: !widget.me.isAdmin,
                  ),
                  if (widget.me.isAdmin)
                    UserControls(
                      userAdmin: widget.userAdmin,
                      user: _user,
                      isMe: _user.uuid == widget.me.user?.uuid,
                      onChanged: (user) {
                        // They may have gone back before it was done
                        if (mounted) setState(() => _user = user);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
