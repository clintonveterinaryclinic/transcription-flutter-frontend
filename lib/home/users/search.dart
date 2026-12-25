import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../generated/cvc/transcription/user/v1/types.pb.dart' show User;
import '../../session.dart';
import '../../util/enum_label.dart';
import '../my_details.dart';
import '../admin/register_dialog.dart';
import '../admin/user_admin.dart';
import 'user_details.dart';
import 'user_page.dart';

/// Finds users, and opens their page. Needs at least the STAFF privileges.
/// Admins can also add users here.
class UserSearch extends StatefulWidget {
  const UserSearch({
    super.key,
    required this.session,
    required this.me,
    required this.userAdmin,
  });

  final Session session;
  final MyDetails me;

  /// Only used if [me] is an admin
  final UserAdmin userAdmin;

  @override
  State<UserSearch> createState() => _UserSearchState();
}

class _UserSearchState extends State<UserSearch> {
  // So there isn't a request for every letter
  static const _typingDelay = Duration(milliseconds: 300);

  final _query = TextEditingController();
  Timer? _typing;

  // Counts the searches, to ignore the results of all but the last one
  int _searches = 0;

  // Null until the first search is done
  List<User>? _users;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onTyped(String _) {
    _typing?.cancel();
    _typing = Timer(_typingDelay, _search);
  }

  Future<void> _search() async {
    final search = ++_searches;
    List<User>? users;
    String? error;
    try {
      users = await widget.session.searchForUsers(_query.text);
    } on RequestException catch (e) {
      error = e.message;
    }
    if (!mounted || search != _searches) return;
    setState(() {
      // Keep the old ones if it didn't work
      _users = users ?? _users;
      _error = error;
    });
  }

  Future<void> _open(User user) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            UserPage(user: user, me: widget.me, userAdmin: widget.userAdmin),
      ),
    );
    // They may have been changed
    if (mounted) await _search();
  }

  Future<void> _add() async {
    final user = await showRegisterDialog(context, widget.userAdmin);
    if (user == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('@${user.username} was added')));
    await _search();
  }

  Widget _results(List<User> users) {
    if (users.isEmpty) return const Center(child: Text('Nobody was found'));
    return RefreshIndicator(
      onRefresh: _search,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        // So the last one can be scrolled above the button
        padding: const EdgeInsets.only(bottom: 88),
        itemCount: users.length,
        itemBuilder: (context, index) {
          final user = users[index];
          return ListTile(
            leading: UserAvatar(user: user),
            title: Text('${user.firstName} ${user.lastName}'),
            subtitle: Text('@${user.username}'),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(enumLabel(user.state)),
                if (hasPrivilegesToShow(user)) Text(enumLabel(user.privileges)),
              ],
            ),
            onTap: () => _open(user),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: ListenableBuilder(
        listenable: widget.me,
        builder: (context, _) => widget.me.isAdmin
            ? FloatingActionButton.extended(
                onPressed: _add,
                icon: const Icon(Icons.person_add),
                label: const Text('Add user'),
              )
            : const SizedBox.shrink(),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _query,
                  onChanged: _onTyped,
                  decoration: InputDecoration(
                    labelText: 'Search for users',
                    prefixIcon: const Icon(Icons.search),
                    // Pulling down to refresh doesn't work with a mouse
                    suffixIcon: IconButton(
                      onPressed: _search,
                      tooltip: 'Refresh',
                      icon: const Icon(Icons.refresh),
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  autocorrect: false,
                ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              Expanded(
                child: switch (_users) {
                  final users? => _results(users),
                  null when _error == null => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  null => const SizedBox.shrink(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
