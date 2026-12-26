import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../generated/cvc/transcription/util/problem.pb.dart';
import '../session.dart';
import 'problems.dart';

enum _InputKind {
  words,
  text,
  username,
  url,
  number,
  choice,
  password,
  readOnly,
}

/// An input of a [RequestDialog], for a field of its request
class RequestInput {
  const RequestInput(this.field, this.label, {this.value = ''})
    : choices = const {},
      _kind = _InputKind.words;

  /// Can have more than one line
  const RequestInput.text(this.field, this.label, {this.value = ''})
    : choices = const {},
      _kind = _InputKind.text;

  /// Without a capital letter at the start
  const RequestInput.username(this.field, this.label)
    : value = '',
      choices = const {},
      _kind = _InputKind.username;

  const RequestInput.url(this.field, this.label, {this.value = ''})
    : choices = const {},
      _kind = _InputKind.url;

  /// Only digits, that fit in an int32
  const RequestInput.number(this.field, this.label)
    : value = '',
      choices = const {},
      _kind = _InputKind.number;

  /// Picks one of the keys of [choices]. Starts without one if [value] isn't one of
  /// them.
  const RequestInput.choice(
    this.field,
    this.label, {
    this.value = '',
    required this.choices,
  }) : _kind = _InputKind.choice;

  /// Hidden, sent exactly as it was typed, and always sent
  const RequestInput.password(this.field, this.label)
    : value = '',
      choices = const {},
      _kind = _InputKind.password;

  /// Only shown, never sent
  const RequestInput.readOnly(this.field, this.label, {required this.value})
    : choices = const {},
      _kind = _InputKind.readOnly;

  final Field field;
  final String label;

  /// What it starts with
  final String value;

  /// What can be picked, and how it's shown
  final Map<String, String> choices;

  final _InputKind _kind;
  bool get _isPassword => _kind == _InputKind.password;
  bool get _isReadOnly => _kind == _InputKind.readOnly;
}

/// An input that isn't a text or a list of choices, like for a date
class CustomInput extends RequestInput {
  const CustomInput(
    super.field,
    super.label, {
    super.value,
    required this.builder,
  });

  /// Gets the validator for its [FormField], and what to call when it's changed
  final Widget Function(
    FormFieldValidator<String> validator,
    ValueChanged<String> onChanged,
  )
  builder;
}

/// Asks for the fields of a request and sends it. Stays open if it doesn't work,
/// and shows the problems on the inputs they are about.
class RequestDialog extends StatefulWidget {
  const RequestDialog({
    super.key,
    required this.title,
    this.message,
    required this.inputs,
    this.action = 'Save',
    this.confirm,
    this.sendUnedited = false,
    required this.submit,
  });

  final String title;
  final String? message;
  final List<RequestInput> inputs;

  /// Label of the button that sends it
  final String action;

  /// Called before [submit]. If it's false, nothing is sent and this stays open.
  final Future<bool> Function(Map<Field, String> edited)? confirm;

  /// If [submit] is also called when nothing was edited. For adding something, so
  /// the server can say what is missing.
  final bool sendUnedited;

  /// Sends the request with the inputs that were edited, trimmed. Not called if
  /// there are none, except with [sendUnedited]. Throws a [RequestException] if it
  /// doesn't work.
  final Future<void> Function(Map<Field, String> edited) submit;

  /// Completes with true if the request was sent, or null if it was canceled
  Future<bool?> show(BuildContext context) => showDialog(
    context: context,
    // Clicking next to it by accident would lose what they typed
    barrierDismissible: false,
    builder: (_) => this,
  );

  @override
  State<RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends State<RequestDialog> {
  late final _controllers = {
    for (final input in widget.inputs)
      input.field: TextEditingController(text: input.value),
  };

  bool _saving = false;
  bool _showPassword = false;

  // What the server said about the inputs. It checks them, so the limits are
  // only in one place.
  Map<Field, String> _fieldErrors = const {};

  // Why it didn't work, if it isn't about one of the inputs
  String? _error;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _close([bool? sent]) {
    // Not if it's already closing, that would close the page behind it
    if (mounted && ModalRoute.of(context)!.isCurrent) {
      Navigator.of(context).pop(sent);
    }
  }

  Future<void> _save() async {
    if (_saving) return;

    // Only what was edited, so this can't undo a change that someone else made
    // to another field in the meantime
    final edited = <Field, String>{};
    for (final input in widget.inputs) {
      final text = _controllers[input.field]!.text;
      if (input._isPassword) {
        edited[input.field] = text;
      } else if (text.trim() != input.value) {
        edited[input.field] = text.trim();
      }
    }
    if (edited.isEmpty && !widget.sendUnedited) return _close();
    if (widget.confirm case final confirm?) {
      if (!await confirm(edited) || !mounted) return;
    }

    setState(() {
      _saving = true;
      _fieldErrors = const {};
      _error = null;
    });
    try {
      await widget.submit(edited);
      _close(true);
    } on RequestException catch (e) {
      if (e.problems.isEmpty) {
        _error = e.message;
      } else {
        // Inputs that are read only don't show errors
        final split = splitProblems(e.problems, {
          for (final input in widget.inputs)
            if (!input._isReadOnly) input.field,
        });
        _fieldErrors = split.fieldErrors;
        _error = split.general;
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _input(RequestInput input) {
    final isLast =
        input == widget.inputs.lastWhere((input) => !input._isReadOnly);
    void onChanged() {
      if (_fieldErrors.containsKey(input.field)) {
        setState(() => _fieldErrors = {..._fieldErrors}..remove(input.field));
      }
    }

    if (input is CustomInput) {
      return input.builder((_) => _fieldErrors[input.field], (value) {
        _controllers[input.field]!.text = value;
        onChanged();
      });
    }
    if (input._kind == _InputKind.choice) {
      return DropdownButtonFormField<String>(
        initialValue: input.choices.containsKey(input.value)
            ? input.value
            : null,
        // So a long one doesn't make it wider than the popup
        isExpanded: true,
        items: [
          for (final MapEntry(:key, :value) in input.choices.entries)
            DropdownMenuItem(
              value: key,
              child: Text(value, overflow: TextOverflow.ellipsis),
            ),
        ],
        validator: (_) => _fieldErrors[input.field],
        onChanged: (value) {
          _controllers[input.field]!.text = value!;
          onChanged();
        },
        decoration: InputDecoration(
          labelText: input.label,
          border: const OutlineInputBorder(),
          errorMaxLines: 3,
        ),
      );
    }
    final isText = input._kind == _InputKind.text;
    return TextFormField(
      minLines: isText ? 5 : null,
      maxLines: isText ? 12 : 1,
      controller: _controllers[input.field],
      enabled: !input._isReadOnly,
      validator: (_) => _fieldErrors[input.field],
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(
        labelText: input.label,
        alignLabelWithHint: isText,
        border: const OutlineInputBorder(),
        errorMaxLines: 3,
        suffixIcon: input._isPassword
            ? IconButton(
                onPressed: () => setState(() => _showPassword = !_showPassword),
                tooltip: _showPassword ? 'Hide password' : 'Show password',
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                ),
              )
            : null,
      ),
      obscureText: input._isPassword && !_showPassword,
      autocorrect: isText || input._kind == _InputKind.words,
      enableSuggestions: isText || input._kind == _InputKind.words,
      textCapitalization: switch (input._kind) {
        _InputKind.words => TextCapitalization.words,
        _InputKind.text => TextCapitalization.sentences,
        _ => TextCapitalization.none,
      },
      keyboardType: switch (input._kind) {
        _InputKind.number => TextInputType.number,
        _InputKind.url => TextInputType.url,
        _InputKind.text => TextInputType.multiline,
        _ => null,
      },
      inputFormatters: [
        if (input._kind == _InputKind.number) ...[
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(9),
        ],
      ],
      textInputAction: isText
          ? TextInputAction.newline
          : isLast
          ? TextInputAction.done
          : TextInputAction.next,
      onFieldSubmitted: isLast ? (_) => _save() : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Form(
          autovalidateMode: AutovalidateMode.always,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              // Blank leaves room for the label on the border of the first input
              if (widget.message case final message?)
                Text(message)
              else
                const SizedBox.shrink(),
              for (final input in widget.inputs) _input(input),
              if (_error case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _close, child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : widget.action),
        ),
      ],
    );
  }
}
