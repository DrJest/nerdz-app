import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/util.dart';
import 'package:provider/provider.dart';

/// Asks why [what] (e.g. "this post") is reported and sends the report to the administrators.
/// [kind], [target] and [project] say what it is, as in [NerdzApi.report].
Future<void> reportContent(
  BuildContext context, {
  required String kind,
  required int target,
  required String what,
  bool project = false,
}) async {
  final api = context.read<NerdzApi>();
  final sent = await showDialog<bool>(
    context: context,
    builder: (_) => _ReportDialog(
      what: what,
      send: (reason, note) => api.report(kind: kind, target: target, project: project, reason: reason, note: note),
    ),
  );
  if ((sent ?? false) && context.mounted) {
    showInfo(context, 'Thank you: the administrators received your report');
  }
}

class _ReportDialog extends StatefulWidget {
  const new({required this.what, required this.send});

  final String what;
  final Future<void> Function(String reason, String note) send;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _note = TextEditingController();
  String? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.send(reason, _note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text('Report ${widget.what}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('The administrators of NERDZ will review it. Why are you reporting it?'),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _reason,
            onChanged: (r) => _sending ? null : setState(() => _reason = r),
            child: Column(
              children: [
                for (final MapEntry(key: value, value: label) in reportReasons.entries)
                  RadioListTile<String>(value: value, title: Text(label), contentPadding: EdgeInsets.zero, dense: true),
              ],
            ),
          ),
          if (_reason == 'child_safety')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                "Don't copy, save or share the content, not even to report it: "
                'the report tells the administrators where it is.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          TextField(
            controller: _note,
            enabled: !_sending,
            maxLength: 2000,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Details (optional)', border: OutlineInputBorder()),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(onPressed: _sending ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: _reason == null || _sending ? null : _send,
          child: _sending
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Report'),
        ),
      ],
    );
  }
}
