import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/ui/screens/quick_find_screen.dart';

/// Smooth Things 3-style fade + gentle slide route for Quick Find.
Route<void> buildQuickFindRoute() {
  return PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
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
/// Triggers immediately upon pointer release when pulled down past [_triggerThreshold]
/// (ignoring ballistic upward flick bounces).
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
  static const double _armThreshold = 62.0;
  static const double _disarmThreshold = 44.0;
  double _pullDistance = 0.0;
  bool _armed = false;
  bool _opening = false;
  bool _startedAtTop = false;
  int _activePointers = 0;

  bool get _pointerDown => _activePointers > 0;

  void _triggerQuickFind() {
    if (_opening) return;
    _opening = true;
    setState(() {
      _pullDistance = 0.0;
      _armed = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _opening = false;
        return;
      }
      if (widget.onTriggered != null) {
        widget.onTriggered!();
      } else {
        await Navigator.of(context).push(buildQuickFindRoute());
      }
      _opening = false;
    });
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _startedAtTop = notification.metrics.pixels <= 2.0;
      }
    } else if (notification is ScrollUpdateNotification) {
      final pixels = notification.metrics.pixels;
      final isUserDragging = _pointerDown && notification.dragDetails != null;

      if (isUserDragging && _startedAtTop && pixels < 0) {
        final dist = (-pixels).clamp(0.0, 130.0);
        // Hysteresis prevents slight thumb roll-off right before lift from disarming.
        final nowArmed =
            _armed ? dist >= _disarmThreshold : dist >= _armThreshold;
        if (nowArmed && !_armed) {
          HapticFeedback.mediumImpact();
        }
        if ((dist - _pullDistance).abs() > 0.5 || nowArmed != _armed) {
          setState(() {
            _pullDistance = dist;
            _armed = nowArmed;
          });
        }
      } else if (isUserDragging && pixels >= 0) {
        // User deliberately pushed back up before lifting finger -> cancel
        if (_pullDistance > 0 || _armed) {
          setState(() {
            _pullDistance = 0.0;
            _armed = false;
          });
        }
      } else if (!_pointerDown && !_armed && _pullDistance > 0) {
        // Bounce back cleanly when not armed
        final dist = pixels < 0 ? (-pixels).clamp(0.0, 130.0) : 0.0;
        if ((dist - _pullDistance).abs() > 0.5 || dist == 0.0) {
          setState(() => _pullDistance = dist);
        }
      }
    } else if (notification is ScrollEndNotification) {
      if (!_pointerDown && !_armed && _pullDistance > 0) {
        setState(() => _pullDistance = 0.0);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final progress = (_pullDistance / _armThreshold).clamp(0.0, 1.0);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _activePointers++,
      onPointerUp: (_) {
        _activePointers = (_activePointers - 1).clamp(0, 99);
        if (_activePointers == 0) {
          if (_armed) {
            _triggerQuickFind();
          } else if (_pullDistance > 0) {
            setState(() => _pullDistance = 0.0);
          }
        }
      },
      onPointerCancel: (_) {
        _activePointers = (_activePointers - 1).clamp(0, 99);
        if (_activePointers == 0 && (_pullDistance > 0 || _armed)) {
          setState(() {
            _pullDistance = 0.0;
            _armed = false;
          });
        }
      },
      child: NotificationListener<ScrollNotification>(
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
                        scale: 0.86 + 0.14 * progress,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 130),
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
      ),
    );
  }
}
