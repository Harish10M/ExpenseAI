import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Timing shared by the Android shell and its sheets.
abstract final class AppMotion {
  static const feedback = Duration(milliseconds: 160);
  static const page = Duration(milliseconds: 340);
  static const exit = Duration(milliseconds: 220);
  static const chart = Duration(milliseconds: 520);
  static const curve = Curves.easeOutCubic;
  static const entranceCurve = Cubic(.18, .86, .26, 1);

  static Duration duration(
    BuildContext context, [
    Duration normal = feedback,
  ]) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;

  static AnimationStyle sheet(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(duration: page, reverseDuration: exit);
}

/// One finite timeline per chart, replayed when its tab becomes visible.
class ChartEntrance extends StatefulWidget {
  const ChartEntrance({
    super.key,
    required this.builder,
    this.replayOnActivation = true,
    this.revision,
  });

  final Widget Function(BuildContext context, Animation<double> progress)
  builder;
  final bool replayOnActivation;
  final Object? revision;

  static const _duration = Duration(milliseconds: 1550);
  static final _spring = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: 1.12), weight: 69),
    TweenSequenceItem(tween: Tween(begin: 1.12, end: .97), weight: 16),
    TweenSequenceItem(tween: Tween(begin: .97, end: 1), weight: 15),
  ]);

  static Widget bar({
    required Animation<double> progress,
    required int index,
    Axis axis = Axis.vertical,
    required Widget child,
  }) {
    final horizontal = axis == Axis.horizontal;
    final delay = horizontal ? 125 : 85;
    final length = horizontal ? 800 : 850;
    return AnimatedBuilder(
      animation: progress,
      child: child,
      builder: (context, child) {
        final elapsed = progress.value * _duration.inMilliseconds;
        final t = ((elapsed - index.clamp(0, 6) * delay) / length).clamp(
          0.0,
          1.0,
        );
        final eased = AppMotion.entranceCurve.transform(t);
        final scale = horizontal ? eased : _spring.transform(eased);
        return Transform.scale(
          alignment: horizontal
              ? AlignmentDirectional.centerStart
              : Alignment.bottomCenter,
          scaleX: horizontal ? scale : 1,
          scaleY: horizontal ? 1 : scale,
          transformHitTests: false,
          child: child,
        );
      },
    );
  }

  @override
  State<ChartEntrance> createState() => _ChartEntranceState();
}

class _ChartEntranceState extends State<ChartEntrance>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: ChartEntrance._duration,
    value: 1,
  );
  bool _visible = false;
  bool _waitingForViewport = false;
  bool _checkScheduled = false;
  bool _pendingEntrance = true;
  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_scheduleVisibilityCheck);
      _scroll = scroll;
      _scroll?.addListener(_scheduleVisibilityCheck);
    }
    final visible =
        TickerMode.of(context) && !MediaQuery.disableAnimationsOf(context);
    if (visible &&
        !_visible &&
        (_pendingEntrance || widget.replayOnActivation)) {
      _prepareEntrance();
    } else if (!visible) {
      _waitingForViewport = false;
      _progress.value = 1;
    }
    _visible = visible;
  }

  @override
  void didUpdateWidget(ChartEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) {
      _pendingEntrance = true;
      if (_visible) _prepareEntrance();
    }
  }

  void _prepareEntrance() {
    _progress.value = 0;
    _waitingForViewport = true;
    _scheduleVisibilityCheck();
  }

  void _scheduleVisibilityCheck() {
    if (_checkScheduled || !_waitingForViewport) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (!mounted || !_waitingForViewport) return;
      final chart = context.findRenderObject();
      if (chart == null || !chart.attached) return;
      final viewport = RenderAbstractViewport.maybeOf(chart);
      if (viewport != null) {
        final bounds = MatrixUtils.transformRect(
          chart.getTransformTo(viewport),
          chart.paintBounds,
        );
        final overlap = bounds.intersect(viewport.paintBounds);
        if (overlap.isEmpty || overlap.height < bounds.height * .02) return;
      }
      _waitingForViewport = false;
      _pendingEntrance = false;
      _progress.forward();
    });
  }

  @override
  void dispose() {
    _scroll?.removeListener(_scheduleVisibilityCheck);
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _progress);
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
    duration: const Duration(milliseconds: 490),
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
        final t = reduced
            ? 1.0
            : AppMotion.entranceCurve.transform(_controller.value);
        return Opacity(
          opacity: .25 + .75 * t,
          child: Transform.translate(
            offset: Offset(_direction * 42 * (1 - t), 0),
            child: Transform.scale(scale: .98 + .02 * t, child: child),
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
