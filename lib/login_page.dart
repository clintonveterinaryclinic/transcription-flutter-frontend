import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'generated/cvc/transcription/util/problem.pb.dart';
import 'session.dart';
import 'util/channel.dart';
import 'util/problems.dart';

/// Logs in with a password, and either a username or a user code.
///
/// The server rejects a login that has both, so filling in one disables the
/// other.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.session});

  final Session session;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.session.host);
  final _username = TextEditingController();
  final _userCode = TextEditingController();
  final _password = TextEditingController();

  // Errors only show once the user has tried to log in
  bool _submitted = false;

  bool _loggingIn = false;

  // Fields of the login request that have an input here
  static final _inputs = {Field.USERNAME, Field.USER_CODE, Field.PASSWORD};

  // What the server said about the inputs. The validators return these, because
  // forceErrorText would stop the form from being submitted again.
  Map<Field, String> _fieldErrors = const {};

  // Why the login failed, if it isn't about one of the inputs
  String? _loginError;

  @override
  void dispose() {
    _host.dispose();
    _username.dispose();
    _userCode.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loggingIn) return;
    setState(() {
      _submitted = true;
      _fieldErrors = const {};
      _loginError = null;
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loggingIn = true);
    try {
      final username = _username.text.trim();
      await widget.session.login(
        host: _host.text.trim(),
        username: username.isEmpty ? null : username,
        userCode: int.tryParse(_userCode.text),
        password: _password.text,
      );
    } on RequestException catch (e) {
      if (e.problems.isEmpty) {
        _loginError = e.message;
      } else {
        final split = splitProblems(e.problems, _inputs);
        _fieldErrors = split.fieldErrors;
        _loginError = split.general;
      }
    } finally {
      // The page is already gone if the login worked
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  /// Clears what the server said about the inputs once one of them is edited.
  /// All of them, because a wrong password is also shown on the username.
  void _onEdited(String _) {
    if (_fieldErrors.isNotEmpty) setState(() => _fieldErrors = const {});
  }

  String? _validateHost(String? host) {
    if (host!.trim().isEmpty) return 'Enter the server to log in to';
    return parseHost(host) == null ? 'Enter a valid host' : null;
  }

  String? _validateUsername(String? _) {
    if (_username.text.trim().isEmpty && _userCode.text.isEmpty) {
      return 'Enter a username or user code';
    }
    return _fieldErrors[Field.USERNAME];
  }

  // The username input says if both are missing
  String? _validateUserCode(String? _) => _fieldErrors[Field.USER_CODE];

  String? _validatePassword(String? password) {
    if (password!.isEmpty) return 'Enter your password';
    return _fieldErrors[Field.PASSWORD];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _formKey,
                autovalidateMode: _submitted
                    ? AutovalidateMode.always
                    : AutovalidateMode.disabled,
                child: AutofillGroup(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([_username, _userCode]),
                    builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        Text(
                          'Log in',
                          style: Theme.of(context).textTheme.headlineMedium,
                          textAlign: TextAlign.center,
                        ),
                        TextFormField(
                          controller: _host,
                          validator: _validateHost,
                          decoration: const InputDecoration(
                            labelText: 'Server',
                            hintText: 'localhost:8081',
                            border: OutlineInputBorder(),
                          ),
                          autocorrect: false,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.next,
                        ),
                        // Only the either/or choice is boxed. With the password inside,
                        // it looks like it only goes with the user code.
                        Card.outlined(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 16,
                              children: [
                                TextFormField(
                                  controller: _username,
                                  enabled: _userCode.text.isEmpty,
                                  validator: _validateUsername,
                                  onChanged: _onEdited,
                                  decoration: const InputDecoration(
                                    labelText: 'Username',
                                    border: OutlineInputBorder(),
                                  ),
                                  autocorrect: false,
                                  autofillHints: const [AutofillHints.username],
                                  textInputAction: TextInputAction.next,
                                ),
                                const Text('or', textAlign: TextAlign.center),
                                TextFormField(
                                  controller: _userCode,
                                  enabled: _username.text.isEmpty,
                                  validator: _validateUserCode,
                                  onChanged: _onEdited,
                                  decoration: const InputDecoration(
                                    labelText: 'User code',
                                    border: OutlineInputBorder(),
                                  ),
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    // Any 9 digits fit in the int32 the server expects
                                    LengthLimitingTextInputFormatter(9),
                                  ],
                                  textInputAction: TextInputAction.next,
                                ),
                              ],
                            ),
                          ),
                        ),
                        TextFormField(
                          controller: _password,
                          validator: _validatePassword,
                          onChanged: _onEdited,
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            border: OutlineInputBorder(),
                          ),
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_loginError case final error?)
                          Text(
                            error,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        FilledButton(
                          onPressed: _loggingIn ? null : _submit,
                          child: Text(_loggingIn ? 'Logging in…' : 'Log in'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
