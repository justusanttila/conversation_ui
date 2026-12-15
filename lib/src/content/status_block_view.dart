import 'package:material_ui/material_ui.dart';

import '../model/conversation_block.dart';

class StatusBlockView extends StatelessWidget {
  final StatusBlock block;

  const StatusBlockView({super.key, required this.block});

  @override
  Widget build(BuildContext context) {
    final color = switch (block.phase) {
      ActivityPhase.failed => Theme.of(context).colorScheme.error,
      ActivityPhase.succeeded => Colors.green,
      ActivityPhase.cancelled => Theme.of(context).colorScheme.onSurfaceVariant,
      _ => Theme.of(context).colorScheme.primary,
    };
    final icon = switch (block.phase) {
      ActivityPhase.queued => Icons.schedule,
      ActivityPhase.running => Icons.sync,
      ActivityPhase.succeeded => Icons.check_circle_outline,
      ActivityPhase.failed => Icons.error_outline,
      ActivityPhase.cancelled => Icons.cancel_outlined,
    };

    return Semantics(
      label: '${block.label}, ${block.phase.name}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Flexible(child: Text(block.label)),
          if (block.progress != null) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: 48,
              child: LinearProgressIndicator(
                value: block.progress,
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
