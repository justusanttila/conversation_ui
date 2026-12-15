import 'package:material_ui/material_ui.dart';

class TextBlockView extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const TextBlockView({super.key, required this.text, this.style});

  @override
  Widget build(BuildContext context) => SelectableText(text, style: style);
}
