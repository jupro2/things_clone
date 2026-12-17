import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/ui/screens/quick_find_screen.dart';

/// Smooth Things 3-style fade + gentle scale/slide route for Quick Find.
Route<void> buildQuickFindRoute() {
  return PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 190),
    pageBuilder: (context, animation, secondaryAnimation) =>
        const QuickFindScreen(),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Authentic Things 3 Pull-Down Quick Find wrapper.
/// Wrap around any scrollable body (with [BouncingScrollPhysics]) to allow
/// pulling down past the top edge to trigger global Quick Find with haptic snap.
class PullToQuickFindWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTriggered;

  const PullToQuickFindWrapper({
    super.key,
    required this.child,
    this.onTriggered,
  });

  /// Standard iOS-style rubber-band physics so pull-down works smoothly on Android too.
  static const ScrollPhysics physics = BouncingScrollPhysics(
    parent: AlwaysScrollableScrollPhysics(),
  );

  @override
  State<PullToQuickFindWrapper> createState() => _PullToQuickFindWrapperState();
}

class _PullToQuickFindWrapperState extends State<PullToQuickFindWrapper> {
  static const double _triggerThreshold = 74.0;
  double _pullDistance = 0.0;
  bool _armed = false;
  bool _opening = false;

  bool _handleScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification is ScrollUpdateNotification) {
      final pixels = notification.metrics.pixels;
      if (pixels < 0) {
        final dist = (-pixels).clamp(0.0, 120.0);
        // Only arm when the user is deliberately dragging down (ignore ballistic flick bounce!)
        final isUserDragging = notification.dragDetails != null;
        final nowArmed = isUserDragging ? (dist >= _triggerThreshold) : _armed;
        if (nowArmed && !_armed) {
          HapticFeedback.mediumImpact();
        }
        if ((dist - _pullDistance).abs() > 0.5 || nowArmed != _armed) {
          setState(() {
            _pullDistance = isUserDragging ? dist : (_armed ? dist : 0.0);
            _armed = nowArmed;
          });
        }
      } else if (_pullDistance > 0 || _armed) {
        setState(() {
          _pullDistance = 0.0;
          _armed = false;
        });
      }
    } else if (notification is ScrollEndNotification) {
      if (_armed && !_opening) {
        _opening = true;
        setState(() {
          _pullDistance = 0.0;
          _armed = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          if (widget.onTriggered != null) {
            widget.onTriggered!();
          } else {
            await Navigator.of(context).push(buildQuickFindRoute());
          }
          _opening = false;
        });
      } else if (_pullDistance > 0) {
        setState(() {
          _pullDistance = 0.0;
          _armed = false;
        });
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final progress = (_pullDistance / _triggerThreshold).clamp(0.0, 1.0);

    return NotificationListener<ScrollNotification>(
      onNotification: _handleScroll,
      child: Stack(
        children: [
          widget.child,
          if (_pullDistance > 6)
            Positioned(
              top: 8 + (progress * 10),
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Opacity(
                    opacity: progress,
                    child: Transform.scale(
                      scale: 0.85 + 0.15 * progress,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _armed
                              ? ThingsColors.primaryBlue
                              : palette.cardBg,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.10),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                          border: Border.all(
                            color: _armed
                                ? ThingsColors.primaryBlue
                                : palette.divider,
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.search,
                              size: 15,
                              color: _armed
                                  ? Colors.white
                                  : palette.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _armed ? '松手打开快速查找' : '下拉快速查找',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _armed
                                    ? Colors.white
                                    : palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
