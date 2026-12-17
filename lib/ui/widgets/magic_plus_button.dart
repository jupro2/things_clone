import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/providers/ui_state_providers.dart';

/// Payload carried when dragging the Things 3 Magic Plus Button.
class MagicPlusPayload {
  const MagicPlusPayload();
}

/// Signature Things 3 floating blue "+" button.
/// - Tap: triggers [onTap] with a tactile spring press bounce.
/// - Drag ([enableMagicDrag] = true): lifts the "+" button under your finger and
///   activates live insertion gaps ([MagicPlusDropSlot]) across the list!
class MagicPlusButton extends ConsumerStatefulWidget {
  final VoidCallback onTap;
  final bool enableMagicDrag;
  final String? tooltip;

  const MagicPlusButton({
    super.key,
    required this.onTap,
    this.enableMagicDrag = true,
    this.tooltip,
  });

  @override
  ConsumerState<MagicPlusButton> createState() => _MagicPlusButtonState();
}

class _MagicPlusButtonState extends ConsumerState<MagicPlusButton> {
  bool _pressed = false;

  Widget _buildOrb({double scale = 1.0, bool glowing = false}) {
    return AnimatedScale(
      scale: scale,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOutBack,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: ThingsColors.primaryBlue,
          boxShadow: [
            BoxShadow(
              color: ThingsColors.primaryBlue
                  .withValues(alpha: glowing ? 0.52 : 0.36),
              blurRadius: glowing ? 22 : 14,
              spreadRadius: glowing ? 2 : 0,
              offset: Offset(0, glowing ? 8 : 6),
            ),
          ],
        ),
        child: const Icon(
          Icons.add_rounded,
          color: Colors.white,
          size: 30,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final buttonChild = GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: _buildOrb(scale: _pressed ? 0.88 : 1.0),
    );

    if (!widget.enableMagicDrag) {
      return Tooltip(
        message: widget.tooltip ?? '新建待办',
        child: buttonChild,
      );
    }

    return Tooltip(
      message: widget.tooltip ?? '点按新建 · 拖动可插入任意位置',
      child: Draggable<MagicPlusPayload>(
        data: const MagicPlusPayload(),
        maxSimultaneousDrags: 1,
        onDragStarted: () {
          setState(() => _pressed = false);
          HapticFeedback.mediumImpact();
          ref.read(magicPlusDraggingProvider.notifier).setDragging(true);
        },
        onDragEnd: (_) {
          ref.read(magicPlusDraggingProvider.notifier).setDragging(false);
        },
        onDraggableCanceled: (_, _) {
          ref.read(magicPlusDraggingProvider.notifier).setDragging(false);
        },
        feedback: Material(
          color: Colors.transparent,
          child: _buildOrb(scale: 1.12, glowing: true),
        ),
        childWhenDragging: Opacity(
          opacity: 0.22,
          child: _buildOrb(scale: 0.85),
        ),
        child: buttonChild,
      ),
    );
  }
}

/// Live drop slot placed between items in a list.
/// Invisible (height 0) during normal browsing; when Magic Plus is being dragged,
/// it smoothly opens into a generous hit target and splits the list apart with
/// an animated Things 3 insertion placeholder when hovered!
class MagicPlusDropSlot extends ConsumerStatefulWidget {
  final VoidCallback onDrop;
  final String label;
  final bool isExpandedEmptyZone;

  const MagicPlusDropSlot({
    super.key,
    required this.onDrop,
    this.label = '松手在此处新建待办',
    this.isExpandedEmptyZone = false,
  });

  @override
  ConsumerState<MagicPlusDropSlot> createState() => _MagicPlusDropSlotState();
}

class _MagicPlusDropSlotState extends ConsumerState<MagicPlusDropSlot> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final isDragging = ref.watch(magicPlusDraggingProvider);
    final palette = ThingsPalette.of(context);

    if (!isDragging && !_hovering) {
      return const SizedBox.shrink();
    }

    return DragTarget<MagicPlusPayload>(
      onWillAcceptWithDetails: (_) {
        if (!_hovering) {
          HapticFeedback.selectionClick();
          setState(() => _hovering = true);
        }
        return true;
      },
      onLeave: (_) {
        if (_hovering) {
          setState(() => _hovering = false);
        }
      },
      onAcceptWithDetails: (_) {
        HapticFeedback.mediumImpact();
        setState(() => _hovering = false);
        ref.read(magicPlusDraggingProvider.notifier).setDragging(false);
        widget.onDrop();
      },
      builder: (context, candidateData, rejectedData) {
        final active = candidateData.isNotEmpty || _hovering;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: active
              ? 58
              : (widget.isExpandedEmptyZone ? 54 : 18),
          margin: EdgeInsets.symmetric(
            horizontal: active ? 12 : 18,
            vertical: active ? 6 : 0,
          ),
          decoration: BoxDecoration(
            color: active
                ? ThingsColors.primaryBlue.withValues(
                    alpha: palette.isDark ? 0.18 : 0.09,
                  )
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: active
                ? Border.all(
                    color: ThingsColors.primaryBlue.withValues(alpha: 0.65),
                    width: 1.4,
                  )
                : null,
          ),
          alignment: Alignment.center,
          child: active
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4.5),
                        border: Border.all(
                          color: ThingsColors.primaryBlue,
                          width: 1.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.label,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: ThingsColors.primaryBlue,
                      ),
                    ),
                  ],
                )
              : Center(
                  child: Container(
                    height: 2,
                    width: 48,
                    decoration: BoxDecoration(
                      color: ThingsColors.primaryBlue.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
