import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';

const _never = 'never';
const _onDate = 'date';

/// A number is how many days it works
const _choices = {
  '30': '30 days',
  '90': '90 days',
  '365': '1 year',
  _onDate: 'Until a date',
  _never: 'Never',
};

/// What an [ExpirationInput] starts with
const defaultExpiration = '90';

/// What was picked in an [ExpirationInput], as a Unix timestamp in seconds. Has neither
/// if they didn't pick a date.
({Int64? expiration, bool never}) parseExpiration(String picked, DateTime now) {
  final days = int.tryParse(picked);
  final until = days == null
      ? DateTime.tryParse(picked)
      : now.add(Duration(days: days));
  return (
    expiration: until == null
        ? null
        : Int64(until.millisecondsSinceEpoch ~/ 1000),
    never: picked == _never,
  );
}

/// Picks when something expires. Use [parseExpiration] for what it gives [onChanged].
class ExpirationInput extends StatefulWidget {
  const ExpirationInput({
    super.key,
    required this.label,
    required this.validator,
    required this.now,
    required this.onChanged,
  });

  final String label;

  final FormFieldValidator<String> validator;

  final DateTime Function() now;
  final ValueChanged<String> onChanged;

  @override
  State<ExpirationInput> createState() => _ExpirationInputState();
}

class _ExpirationInputState extends State<ExpirationInput> {
  String _choice = defaultExpiration;

  /// The last day that it works
  DateTime? _date;

  void _choose(String choice) {
    setState(() => _choice = choice);
    if (choice != _onDate) return widget.onChanged(choice);
    _sendDate();
    _pickDate();
  }

  void _sendDate() {
    final date = _date;
    widget.onChanged(
      date == null
          ? ''
          // The end of that day
          : DateTime(
              date.year,
              date.month,
              date.day,
              23,
              59,
              59,
            ).toIso8601String(),
    );
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(widget.now());
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? today.add(const Duration(days: 30)),
      firstDate: today,
      lastDate: DateTime(today.year + 20, today.month, today.day),
      helpText: 'Last day that it works',
    );
    if (date == null || !mounted) return;
    setState(() => _date = date);
    _sendDate();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      DropdownButtonFormField<String>(
        initialValue: _choice,
        isExpanded: true,
        items: [
          for (final MapEntry(:key, :value) in _choices.entries)
            DropdownMenuItem(value: key, child: Text(value)),
        ],
        validator: widget.validator,
        onChanged: (choice) => _choose(choice!),
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: _choice == _never
              ? 'It works until you pause or delete it'
              : null,
          border: const OutlineInputBorder(),
          errorMaxLines: 3,
        ),
      ),
      if (_choice == _onDate)
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_today),
          label: Text(switch (_date) {
            null => 'Pick a date',
            final date => MaterialLocalizations.of(
              context,
            ).formatMediumDate(date),
          }),
        ),
    ],
  );
}
