import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The map view's own indeterminate spinner.
///
/// Drawn with the widgets layer only, so the package does not depend on a
/// design library for a single loading state. It takes its color from the
/// ambient [IconTheme], which a host's app theme already keeps readable
/// against the background.
class SagaLoadingIndicator extends StatefulWidget {
  /// Creates the spinner.
  const SagaLoadingIndicator({super.key});

  @override
  State<SagaLoadingIndicator> createState() => _SagaLoadingIndicatorState();
}

class _SagaLoadingIndicatorState extends State<SagaLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? const Color(0xFF000000);
    return RepaintBoundary(
      child: RotationTransition(
        turns: _controller,
        child: CustomPaint(
          size: const Size.square(36),
          painter: _ArcPainter(color),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter(this.color);

  static const double _strokeWidth = 4;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawArc(
      (Offset.zero & size).deflate(_strokeWidth / 2),
      -math.pi / 2,
      math.pi * 1.5,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => oldDelegate.color != color;
}
