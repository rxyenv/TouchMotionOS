import 'package:flutter/material.dart';

/// Tappable wrapper that participates in focus traversal and paints a
/// visible ring when focused, so controller users can see where they are.
/// Use it for custom controller-focusable actions.
class FocusableTap extends StatefulWidget {
  const FocusableTap({
    super.key,
    required this.onTap,
    required this.child,
    this.borderRadius,
    this.autofocus = false,
    this.focusNode,
  });

  final VoidCallback? onTap;
  final Widget child;
  final BorderRadius? borderRadius;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  State<FocusableTap> createState() => _FocusableTapState();
}

class _FocusableTapState extends State<FocusableTap> {
  static const _focusColor = Color(0xFF9360E8);

  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? BorderRadius.circular(20);
    return InkWell(
      onTap: widget.onTap,
      autofocus: widget.autofocus,
      focusNode: widget.focusNode,
      borderRadius: radius,
      onFocusChange: (f) => setState(() => _focused = f),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: _focused
              ? Border.all(color: _focusColor, width: 4)
              : Border.all(color: Colors.transparent, width: 4),
        ),
        child: widget.child,
      ),
    );
  }
}
