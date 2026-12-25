import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/user/v1/types.pb.dart' as types;
import '../../generated/cvc/transcription/user/v1/types.pb.dart' show User;
import '../../util/enum_label.dart';

/// If the privileges of a user are worth showing. New users don't have any until
/// they are approved, but someone who was moved back to pending keeps theirs.
bool hasPrivilegesToShow(User user) =>
    user.state != types.State.PENDING_APPROVAL ||
    user.privileges != types.Privileges.NONE;

String userCodeLabel(User user) =>
    user.hasUserCode() ? '${user.userCode}' : 'Not set';

/// Circle with the initials of a user
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.radius});

  final User user;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final initials = [
      for (final name in [user.firstName, user.lastName])
        if (name.isNotEmpty) name.characters.first.toUpperCase(),
    ].join();
    return CircleAvatar(
      radius: radius,
      child: Text(
        initials,
        style: radius == null
            ? null
            : Theme.of(context).textTheme.headlineMedium,
      ),
    );
  }
}

/// Who a user is, and their details
class UserDetails extends StatelessWidget {
  const UserDetails({
    super.key,
    required this.user,
    this.showPrivileges = true,
    this.more = const [],
  });

  final User user;
  final bool showPrivileges;

  /// Shown below the details
  final List<Widget> more;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        UserAvatar(user: user, radius: 40),
        const SizedBox(height: 16),
        Text(
          '${user.firstName} ${user.lastName}',
          style: textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        Text('@${user.username}', style: textTheme.bodyLarge),
        const SizedBox(height: 16),
        Card.outlined(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              if (user.hasAlias())
                DetailTile(Icons.badge_outlined, 'Alias', user.alias),
              DetailTile(Icons.tag, 'User code', userCodeLabel(user)),
              if (showPrivileges)
                DetailTile(
                  Icons.shield_outlined,
                  'Privileges',
                  enumLabel(user.privileges),
                ),
              ...more,
            ],
          ),
        ),
      ],
    );
  }
}

/// One of the details in [UserDetails]
class DetailTile extends StatelessWidget {
  const DetailTile(this.icon, this.label, this.value, {super.key});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) =>
      ListTile(leading: Icon(icon), title: Text(label), subtitle: Text(value));
}
