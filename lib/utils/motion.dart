import 'package:flutter/material.dart';

/// Timing shared by the Android shell and its sheets.
abstract final class AppMotion {
  static const feedback = Duration(milliseconds: 160);
  static const page = Duration(milliseconds: 260);
  static const exit = Duration(milliseconds: 200);
  static const chart = Duration(milliseconds: 360);
  static const curve = Curves.easeOutCubic;

  static Duration duration(
    BuildContext context, [
    Duration normal = feedback,
  ]) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;

  static AnimationStyle sheet(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(duration: page, reverseDuration: exit);
}

/// Animate only the incoming content. Never retain stale amounts or controls.
class Reveal extends StatelessWidget {
  const Reveal({
    super.key,
    required this.child,
    this.offset = const Offset(0, 6),
    this.duration = AppMotion.exit,
  });
  final Widget child;
  final Offset offset;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: AppMotion.duration(context, duration),
      curve: AppMotion.curve,
      builder: (context, t, child) => Transform.translate(
        offset: offset * (reduce ? 0 : 1 - t),
        child: Opacity(opacity: reduce ? 1 : .55 + .45 * t, child: child),
      ),
      child: child,
    );
  }
}

/// Keep labels exact while the visual indicator catches up with a new value.
class ProgressTrack extends StatelessWidget {
  const ProgressTrack({
    super.key,
    required this.value,
    this.height = 6,
    this.duration = AppMotion.chart,
    this.color,
    this.background,
    this.label,
  });
  final double value, height;
  final Duration duration;
  final Color? color, background;
  final String? label;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value),
    duration: AppMotion.duration(context, duration),
    curve: AppMotion.curve,
    builder: (context, t, _) => LinearProgressIndicator(
      value: MediaQuery.disableAnimationsOf(context) ? value : t,
      minHeight: height,
      borderRadius: BorderRadius.circular(height / 2),
      color: color,
      backgroundColor: background,
      semanticsLabel: label,
      semanticsValue: (value * 100).round().toString(),
    ),
  );
}

class PressFeedback extends StatefulWidget {
  const PressFeedback({super.key, required this.child});
  final Widget child;
  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool pressed = false;
  void change(bool next) {
    if (pressed != next) setState(() => pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => change(true),
      onPointerUp: (_) => change(false),
      onPointerCancel: (_) => change(false),
      onPointerMove: (event) {
        if (pressed &&
            !(Offset.zero & context.size!).contains(event.localPosition))
          change(false);
      },
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: pressed && !reduced ? 0.985 : 1.0),
        builder: (_, s, child) =>
            Transform.scale(scale: s, transformHitTests: false, child: child),
        duration: AppMotion.duration(
          context,
          Duration(milliseconds: pressed ? 70 : 120),
        ),
        curve: AppMotion.curve,
        child: widget.child,
      ),
    );
  }
}

class SavedMessage extends StatelessWidget {
  const SavedMessage(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Row(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: reduce ? 1 : 0, end: 1),
          duration: AppMotion.duration(context, AppMotion.page),
          curve: AppMotion.curve,
          builder: (context, t, _) => CustomPaint(
            size: const Size.square(21),
            painter: _CheckPainter(
              reduce ? 1 : t,
              DefaultTextStyle.of(context).style.color ??
                  Theme.of(context).colorScheme.onInverseSurface,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ],
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.progress, this.color);
  final double progress;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(2, 11)
      ..lineTo(8, 17)
      ..lineTo(19, 4);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}

/// Keep navigation state, scroll positions and drafts, but pause hidden tickers.
class MotionTabs extends StatefulWidget {
  const MotionTabs({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;
  @override
  State<MotionTabs> createState() => _MotionTabsState();
}

class _MotionTabsState extends State<MotionTabs>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.exit,
    value: 1,
  );
  double _direction = 1;
  @override
  void didUpdateWidget(MotionTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    _direction = widget.index > oldWidget.index ? 1 : -1;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = reduced ? 1.0 : AppMotion.curve.transform(_controller.value);
        return Opacity(
          opacity: .65 + .35 * t,
          child: Transform.translate(
            offset: Offset(_direction * 12 * (1 - t), 0),
            child: child,
          ),
        );
      },
      child: RepaintBoundary(
        child: IndexedStack(
          index: widget.index,
          children: [
            for (final (i, screen) in widget.children.indexed)
              TickerMode(enabled: i == widget.index, child: screen),
          ],
        ),
      ),
    );
  }
}
