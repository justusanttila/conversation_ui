import 'package:material_ui/material_ui.dart';

/// A neutral card shell for structured consumer-owned content.
class ConversationCard extends StatelessWidget {
  final Widget? leading;
  final Widget? header;
  final Widget body;
  final Widget? footer;
  final List<Widget> actions;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  const ConversationCard({
    super.key,
    required this.body,
    this.leading,
    this.header,
    this.footer,
    this.actions = const <Widget>[],
    this.selected = false,
    this.enabled = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      enabled: enabled,
      button: onTap != null,
      child: Card(
        shape: selected
            ? RoundedRectangleBorder(
                side: BorderSide(color: theme.colorScheme.primary, width: 2),
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (header != null) ...[
                        header!,
                        const SizedBox(height: 8),
                      ],
                      body,
                      if (footer != null) ...[
                        const SizedBox(height: 8),
                        footer!,
                      ],
                      if (actions.isNotEmpty)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Wrap(spacing: 4, children: actions),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
