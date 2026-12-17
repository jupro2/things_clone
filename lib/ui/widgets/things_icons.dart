import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/models/view_models.dart';

/// Signature Things 3 Project Pie Progress Circle with smooth animated sweep.
class ProjectPieChart extends StatelessWidget {
  final double progress;
  final double size;
  final Color color;
  final bool isSomeday;

  const ProjectPieChart({
    super.key,
    required this.progress,
    this.size = 20,
    this.color = ThingsColors.projectBlue,
    this.isSomeday = false,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: progress.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, animatedProgress, _) {
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _ProjectPiePainter(
              progress: animatedProgress,
              color: color,
              isSomeday: isSomeday,
            ),
          ),
        );
      },
    );
  }
}

class _ProjectPiePainter extends CustomPainter {
  final double progress;
  final Color color;
  final bool isSomeday;

  _ProjectPiePainter({
    required this.progress,
    required this.color,
    required this.isSomeday,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = (size.width * 0.095).clamp(1.5, 2.6);
    final outerRadius = (size.width - strokeWidth) / 2;

    final ringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    if (isSomeday) {
      const dashCount = 12;
      const sweepPerDash = (2 * math.pi) / dashCount;
      for (int i = 0; i < dashCount; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: outerRadius),
          i * sweepPerDash,
          sweepPerDash * 0.55,
          false,
          ringPaint,
        );
      }
    } else {
      canvas.drawCircle(center, outerRadius, ringPaint);
    }

    if (progress > 0.001) {
      final innerRadius = outerRadius - strokeWidth * 1.15;
      final fillPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      if (progress >= 0.999) {
        canvas.drawCircle(center, innerRadius, fillPaint);
      } else {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: innerRadius),
          -math.pi / 2,
          2 * math.pi * progress,
          true,
          fillPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProjectPiePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.isSomeday != isSomeday;
  }
}

/// Signature Things 3 rounded-square checkbox with tactile spring pop
/// and animated checkmark stroke drawing.
class ThingsCheckbox extends StatefulWidget {
  final bool isCompleted;
  final bool isCanceled;
  final bool isDashed;
  final double size;
  final VoidCallback? onTap;

  const ThingsCheckbox({
    super.key,
    required this.isCompleted,
    this.isCanceled = false,
    this.isDashed = false,
    this.size = 20,
    this.onTap,
  });

  @override
  State<ThingsCheckbox> createState() => _ThingsCheckboxState();
}

class _ThingsCheckboxState extends State<ThingsCheckbox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnim;
  late Animation<double> _checkDrawAnim;
  late Animation<double> _fillAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: (widget.isCompleted || widget.isCanceled) ? 1.0 : 0.0,
    );

    _scaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.82)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.82, end: 1.16)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.16, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(_controller);

    _fillAnim = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
    );

    _checkDrawAnim = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.28, 1.0, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didUpdateWidget(covariant ThingsCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasFilled = oldWidget.isCompleted || oldWidget.isCanceled;
    final isFilled = widget.isCompleted || widget.isCanceled;
    if (!wasFilled && isFilled) {
      _controller.forward(from: 0.0);
    } else if (wasFilled && !isFilled) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final scale =
                _controller.status == AnimationStatus.forward ? _scaleAnim.value : 1.0;
            return Transform.scale(
              scale: scale,
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: CustomPaint(
                  painter: _AnimatedCheckboxPainter(
                    borderColor: palette.checkboxBorder,
                    fillColor: widget.isCanceled
                        ? palette.textMuted
                        : ThingsColors.primaryBlue,
                    isDashed: widget.isDashed,
                    isCanceled: widget.isCanceled,
                    fillProgress: _fillAnim.value,
                    markProgress: _checkDrawAnim.value,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AnimatedCheckboxPainter extends CustomPainter {
  final Color borderColor;
  final Color fillColor;
  final bool isDashed;
  final bool isCanceled;
  final double fillProgress;
  final double markProgress;

  _AnimatedCheckboxPainter({
    required this.borderColor,
    required this.fillColor,
    required this.isDashed,
    required this.isCanceled,
    required this.fillProgress,
    required this.markProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0.8, 0.8, size.width - 1.6, size.height - 1.6);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4.8));

    // Unchecked border (fades out as fill grows)
    if (fillProgress < 1.0) {
      final borderPaint = Paint()
        ..color = borderColor.withValues(alpha: (1.0 - fillProgress).clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;

      if (!isDashed) {
        canvas.drawRRect(rrect, borderPaint);
      } else {
        final path = Path()..addRRect(rrect);
        const dashLen = 3.2;
        const gapLen = 2.6;
        for (final metric in path.computeMetrics()) {
          double distance = 0;
          while (distance < metric.length) {
            final next = (distance + dashLen).clamp(0.0, metric.length);
            canvas.drawPath(metric.extractPath(distance, next), borderPaint);
            distance += dashLen + gapLen;
          }
        }
      }
    }

    // Blue / muted rounded fill
    if (fillProgress > 0.001) {
      final fillPaint = Paint()
        ..color = fillColor.withValues(alpha: fillProgress.clamp(0.0, 1.0))
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, size.height),
          const Radius.circular(4.8),
        ),
        fillPaint,
      );
    }

    // Animated checkmark or X stroke
    if (markProgress > 0.001) {
      final markPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = (size.width * 0.115).clamp(1.8, 2.6)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      if (isCanceled) {
        final p1 = Offset(size.width * 0.30, size.height * 0.30);
        final p2 = Offset(size.width * 0.70, size.height * 0.70);
        final p3 = Offset(size.width * 0.70, size.height * 0.30);
        final p4 = Offset(size.width * 0.30, size.height * 0.70);
        final first = (markProgress * 2).clamp(0.0, 1.0);
        final second = ((markProgress - 0.5) * 2).clamp(0.0, 1.0);
        canvas.drawLine(p1, Offset.lerp(p1, p2, first)!, markPaint);
        if (second > 0) {
          canvas.drawLine(p3, Offset.lerp(p3, p4, second)!, markPaint);
        }
      } else {
        final checkPath = Path()
          ..moveTo(size.width * 0.24, size.height * 0.52)
          ..lineTo(size.width * 0.43, size.height * 0.71)
          ..lineTo(size.width * 0.77, size.height * 0.31);
        for (final metric in checkPath.computeMetrics()) {
          final partial = metric.extractPath(0, metric.length * markProgress);
          canvas.drawPath(partial, markPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedCheckboxPainter oldDelegate) {
    return oldDelegate.borderColor != borderColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.isDashed != isDashed ||
        oldDelegate.isCanceled != isCanceled ||
        oldDelegate.fillProgress != fillProgress ||
        oldDelegate.markProgress != markProgress;
  }
}

/// Things 3 smart list icons with exact authentic colors.
class ThingsSmartListIcon extends StatelessWidget {
  final SmartListType type;
  final double size;

  const ThingsSmartListIcon({
    super.key,
    required this.type,
    this.size = 21,
  });

  static Color colorFor(SmartListType type) {
    return switch (type) {
      SmartListType.inbox => ThingsColors.inboxBlue,
      SmartListType.today => ThingsColors.todayYellow,
      SmartListType.upcoming => ThingsColors.upcomingRed,
      SmartListType.anytime => ThingsColors.anytimeTeal,
      SmartListType.someday => ThingsColors.somedayTan,
      SmartListType.logbook => ThingsColors.logbookGreen,
      SmartListType.trash => ThingsColors.trashGray,
    };
  }

  static String titleFor(SmartListType type) {
    return switch (type) {
      SmartListType.inbox => '收件箱',
      SmartListType.today => '今天',
      SmartListType.upcoming => '计划',
      SmartListType.anytime => '随时',
      SmartListType.someday => '某天',
      SmartListType.logbook => '日志簿',
      SmartListType.trash => '废纸篓',
    };
  }

  @override
  Widget build(BuildContext context) {
    final color = colorFor(type);
    final iconData = switch (type) {
      SmartListType.inbox => CupertinoIcons.tray_fill,
      SmartListType.today => CupertinoIcons.star_fill,
      SmartListType.upcoming => CupertinoIcons.calendar,
      SmartListType.anytime => CupertinoIcons.layers_alt_fill,
      SmartListType.someday => CupertinoIcons.archivebox_fill,
      SmartListType.logbook => CupertinoIcons.book_fill,
      SmartListType.trash => CupertinoIcons.trash_fill,
    };
    return Icon(iconData, size: size, color: color);
  }
}

class AreaBoxIcon extends StatelessWidget {
  final double size;
  final Color? color;

  const AreaBoxIcon({super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    return Icon(
      CupertinoIcons.cube,
      size: size,
      color: color ?? ThingsColors.areaGray,
    );
  }
}
