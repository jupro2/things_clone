import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/widgets/magic_plus_button.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';

/// Payload carried when dragging an existing todo item across sections (Today/Evening or Project Headings).
class TodoDragPayload {
  final String todoId;
  final String title;

  const TodoDragPayload({
    required this.todoId,
    required this.title,
  });
}

/// Automatically scrolls [controller] smoothly when the user drags either the
/// Magic Plus button or a todo card near the top or bottom edge of the viewport.
class DragEdgeAutoScroller extends ConsumerStatefulWidget {
  final ScrollController controller;
  final Widget child;

  const DragEdgeAutoScroller({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  ConsumerState<DragEdgeAutoScroller> createState() =>
      _DragEdgeAutoScrollerState();
}

class _DragEdgeAutoScrollerState extends ConsumerState<DragEdgeAutoScroller> {
  static const double _topEdgeZone = 84.0;
  static const double _bottomEdgeZone = 96.0;
  Timer? _scrollTimer;
  double _velocity = 0.0;

  @override
  void dispose() {
    _stopScrolling();
    super.dispose();
  }

  void _stopScrolling() {
    _scrollTimer?.cancel();
    _scrollTimer = null;
    _velocity = 0.0;
  }

  void _ensureTimerRunning() {
    if (_scrollTimer != null) return;
    _scrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || !widget.controller.hasClients || _velocity == 0) {
        _stopScrolling();
        return;
      }
      final pos = widget.controller.position;
      final target =
          (pos.pixels + _velocity).clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if ((target - pos.pixels).abs() > 0.1) {
        widget.controller.jumpTo(target);
      }
    });
  }

  void _handlePointerMove(PointerMoveEvent event, bool isAnyDragActive) {
    if (!isAnyDragActive) {
      if (_scrollTimer != null) _stopScrolling();
      return;
    }
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final localY = renderBox.globalToLocal(event.position).dy;
    final height = renderBox.size.height;

    if (localY < _topEdgeZone) {
      final ratio = (1.0 - (localY / _topEdgeZone).clamp(0.0, 1.0));
      _velocity = -(3.0 + ratio * 11.0);
      _ensureTimerRunning();
    } else if (localY > height - _bottomEdgeZone) {
      final ratio =
          (1.0 - ((height - localY) / _bottomEdgeZone).clamp(0.0, 1.0));
      _velocity = 3.0 + ratio * 11.0;
      _ensureTimerRunning();
    } else {
      _stopScrolling();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAnyDragActive = ref.watch(magicPlusDraggingProvider) ||
        ref.watch(draggingTodoIdProvider) != null;

    if (!isAnyDragActive && _scrollTimer != null) {
      _stopScrolling();
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerMove: (e) => _handlePointerMove(e, isAnyDragActive),
      onPointerUp: (_) => _stopScrolling(),
      onPointerCancel: (_) => _stopScrolling(),
      child: widget.child,
    );
  }
}

/// Wraps a todo row with [LongPressDraggable] for smooth cross-section drag & drop
/// (e.g. Today Daytime <-> This Evening, or Project Heading A <-> Heading B).
class DraggableTodoCard extends ConsumerWidget {
  final TodoWithDetails item;
  final Widget child;
  final bool enabled;

  const DraggableTodoCard({
    super.key,
    required this.item,
    required this.child,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expandedId = ref.watch(expandedTodoIdProvider);
    final multiSelect = ref.watch(multiSelectProvider);
    final canDrag =
        enabled && !multiSelect.active && expandedId != item.todo.id;

    if (!canDrag) return child;

    final palette = ThingsPalette.of(context);
    final screenWidth = MediaQuery.of(context).size.width;

    return LongPressDraggable<TodoDragPayload>(
      data: TodoDragPayload(todoId: item.todo.id, title: item.todo.title),
      delay: const Duration(milliseconds: 240),
      maxSimultaneousDrags: 1,
      onDragStarted: () {
        HapticFeedback.mediumImpact();
        ref.read(expandedTodoIdProvider.notifier).collapse();
        ref.read(draggingTodoIdProvider.notifier).start(item.todo.id);
      },
      onDragEnd: (_) {
        ref.read(draggingTodoIdProvider.notifier).end();
      },
      onDraggableCanceled: (_, _) {
        ref.read(draggingTodoIdProvider.notifier).end();
      },
      feedback: Material(
        color: Colors.transparent,
        child: Transform.scale(
          scale: 1.02,
          child: Container(
            width: (screenWidth - 36).clamp(220.0, 420.0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: palette.cardBg,
              borderRadius: BorderRadius.circular(13),
              boxShadow: palette.expandedCardShadow,
              border: Border.all(
                color: ThingsColors.primaryBlue.withValues(alpha: 0.45),
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ThingsCheckbox(
                  isCompleted: item.isCompleted,
                  isCanceled: item.isCanceled,
                  isDashed: item.isSomeday,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.todo.title.isEmpty ? '无标题待办' : item.todo.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.25,
        child: child,
      ),
      child: child,
    );
  }
}

/// Unified drop slot that responds smoothly to BOTH Magic Plus drags (insert new todo)
/// and existing Todo drags (move & reorder todo into this exact slot).
class UnifiedDropSlot extends ConsumerStatefulWidget {
  final VoidCallback? onMagicDrop;
  final ValueChanged<String>? onTodoDrop;
  final String magicLabel;
  final String todoMoveLabel;
  final bool isExpandedEmptyZone;

  const UnifiedDropSlot({
    super.key,
    this.onMagicDrop,
    this.onTodoDrop,
    this.magicLabel = '松手在此处新建待办',
    this.todoMoveLabel = '松手移动到此处',
    this.isExpandedEmptyZone = false,
  });

  @override
  ConsumerState<UnifiedDropSlot> createState() => _UnifiedDropSlotState();
}

class _UnifiedDropSlotState extends ConsumerState<UnifiedDropSlot> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final isMagicDragging =
        widget.onMagicDrop != null && ref.watch(magicPlusDraggingProvider);
    final draggingTodoId = ref.watch(draggingTodoIdProvider);
    final isTodoDragging = widget.onTodoDrop != null && draggingTodoId != null;

    if (!isMagicDragging && !isTodoDragging && !_hovering) {
      return const SizedBox.shrink();
    }

    final palette = ThingsPalette.of(context);
    final label = isMagicDragging ? widget.magicLabel : widget.todoMoveLabel;

    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) {
        final data = details.data;
        final accepted = (data is MagicPlusPayload && widget.onMagicDrop != null) ||
            (data is TodoDragPayload && widget.onTodoDrop != null);
        if (accepted && !_hovering) {
          HapticFeedback.selectionClick();
          setState(() => _hovering = true);
        }
        return accepted;
      },
      onLeave: (_) {
        if (_hovering) setState(() => _hovering = false);
      },
      onAcceptWithDetails: (details) {
        HapticFeedback.mediumImpact();
        setState(() => _hovering = false);
        final data = details.data;
        if (data is MagicPlusPayload) {
          ref.read(magicPlusDraggingProvider.notifier).setDragging(false);
          widget.onMagicDrop?.call();
        } else if (data is TodoDragPayload) {
          ref.read(draggingTodoIdProvider.notifier).end();
          widget.onTodoDrop?.call(data.todoId);
        }
      },
      builder: (context, candidateData, rejectedData) {
        final active = candidateData.isNotEmpty || _hovering;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          height: active
              ? 54
              : (widget.isExpandedEmptyZone ? 46 : 16),
          margin: EdgeInsets.symmetric(
            horizontal: active ? 12 : 18,
            vertical: active ? 5 : 0,
          ),
          decoration: BoxDecoration(
            color: active
                ? ThingsColors.primaryBlue.withValues(
                    alpha: palette.isDark ? 0.18 : 0.09,
                  )
                : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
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
                    Icon(
                      isMagicDragging
                          ? Icons.add_circle_outline_rounded
                          : Icons.south_rounded,
                      size: 17,
                      color: ThingsColors.primaryBlue,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      label,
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
                    width: 44,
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
