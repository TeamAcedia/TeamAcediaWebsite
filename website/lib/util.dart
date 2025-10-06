import 'package:flutter/material.dart';

class HoverLinkText extends StatefulWidget {
  final String text;
  final VoidCallback onTap;

  const HoverLinkText({
    super.key,
    required this.text,
    required this.onTap,
  });

  @override
  State<HoverLinkText> createState() => _HoverLinkTextState();
}

class _HoverLinkTextState extends State<HoverLinkText> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.primary;
    final hoverColor = baseColor.withOpacity(0.7); // darker on hover

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Text(
          widget.text,
          style: TextStyle(
            color: _hovering ? hoverColor : baseColor,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }
}
