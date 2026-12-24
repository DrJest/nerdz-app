import 'package:material_ui/material_ui.dart';

/// A bar with a message for the user and a button, below the whole app.
class NoticeBar extends StatelessWidget {
  const new({
    super.key,
    required this.color,
    required this.foreground,
    required this.icon,
    required this.text,
    required this.action,
    required this.onAction,
  });

  final Color color;
  final Color foreground;
  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                text,
                style: TextStyle(color: foreground, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: foreground,
              side: BorderSide(color: foreground),
            ),
            onPressed: onAction,
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}
