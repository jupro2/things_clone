import 'package:flutter/material.dart';
import 'package:things_clone/ui/widgets/magic_plus_button.dart';

/// Signature Things 3 floating blue "+" button (wraps [MagicPlusButton]).
class QuickAddFab extends StatelessWidget {
  final VoidCallback onPressed;
  final String? tooltip;
  final bool enableMagicDrag;

  const QuickAddFab({
    super.key,
    required this.onPressed,
    this.tooltip,
    this.enableMagicDrag = false,
  });

  @override
  Widget build(BuildContext context) {
    return MagicPlusButton(
      onTap: onPressed,
      tooltip: tooltip,
      enableMagicDrag: enableMagicDrag,
    );
  }
}
