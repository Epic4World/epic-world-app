import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// EPIC World: one line of text (a server's name) that glides sideways when it is longer than
/// the room it is given, so the whole name can be read without opening anything.
///
/// The loop: the beginning of the name stays still for two seconds; the text then moves towards
/// the start side of the writing direction (in a right-to-left Persian name the beginning sits
/// at the right and the rest hides on the left, so the text moves to the right) at a steady
/// [velocity] until the end of the name is in view; it waits there for two seconds; it goes
/// back to the beginning (twice as quick); and it waits again. A name that fits stays still,
/// exactly like a plain [Text].
///
/// How it stays cheap and harmless in a long list:
/// - the text is measured with a [TextPainter] at the real width, text scale and direction, so
///   only names that truly overflow get an animation at all;
/// - the text is laid out once at its own full width inside an [OverflowBox] and only moved by a
///   [Transform] within a [ClipRect]: the row keeps its single line height, nothing beside it
///   (flag, ping, tick) is pushed or covered, and the text never spills out of its column;
/// - each tick only rebuilds a [Transform]; the [Text] itself is built once and reused;
/// - the measurement is done in the layout pass and applied after the frame, never during it.
class MarqueeText extends StatefulWidget {
  const MarqueeText(
    this.text, {
    super.key,
    this.style,
    this.startPause = const Duration(seconds: 2),
    this.endPause = const Duration(seconds: 2),
    this.velocity = 48,
  });

  final String text;

  /// Merged over the ambient [DefaultTextStyle], the same way [Text] does it.
  final TextStyle? style;

  /// How long the beginning of the name stays still before it starts to move.
  final Duration startPause;

  /// How long the end of the name stays in view before it goes back.
  final Duration endPause;

  /// Pixels a second while going towards the end of the name (the way back is twice as quick).
  final double velocity;

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);

  /// Width of the text minus the width it is given; zero (or less) when the name fits.
  double _overflow = 0;

  /// 0 at the beginning of the name, 1 when its end is in view.
  Animation<double>? _shift;

  bool _syncScheduled = false;
  double _measured = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Remembers what the layout pass measured and asks for [_sync] after the frame: the
  /// controller must not be started or notified while the tree is being built.
  void _scheduleSync(double overflow) {
    _measured = overflow;
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _sync(_measured);
    });
  }

  void _sync(double overflow) {
    if (!mounted) return;
    // the same overflow as before: the loop already runs on it (or stays still the same way)
    if ((overflow - _overflow).abs() < 0.5) return;
    _controller.stop();
    final Animation<double>? shift;
    if (overflow > 0.5) {
      final forwardMs = math.max(300, (overflow / widget.velocity * 1000).round());
      final backMs = math.max(200, (overflow / (widget.velocity * 2) * 1000).round());
      final startMs = math.max(1, widget.startPause.inMilliseconds);
      final endMs = math.max(1, widget.endPause.inMilliseconds);
      shift = TweenSequence<double>([
        TweenSequenceItem(tween: ConstantTween<double>(0), weight: startMs.toDouble()),
        TweenSequenceItem(tween: Tween<double>(begin: 0, end: 1), weight: forwardMs.toDouble()),
        TweenSequenceItem(tween: ConstantTween<double>(1), weight: endMs.toDouble()),
        TweenSequenceItem(tween: Tween<double>(begin: 1, end: 0), weight: backMs.toDouble()),
      ]).animate(_controller);
      _controller.duration = Duration(milliseconds: startMs + forwardMs + endMs + backMs);
    } else {
      shift = null;
    }
    setState(() {
      _overflow = overflow;
      _shift = shift;
    });
    if (shift != null) {
      _controller.value = 0;
      _controller.repeat();
    }
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    // the style a [Text] with [widget.style] would end up painting with
    final style = DefaultTextStyle.of(context).style.merge(widget.style);

    return LayoutBuilder(
      builder: (context, constraints) {
        // no width to fit into (never on these screens): nothing to measure against, keep it plain
        if (!constraints.hasBoundedWidth) {
          return Text(widget.text, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: widget.style);
        }
        final maxWidth = constraints.maxWidth;
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 1,
          textDirection: direction,
          textScaler: scaler,
          locale: locale,
        )..layout();
        final overflow = math.max(0.0, painter.width - maxWidth);
        if (overflow <= 0.5) {
          // the whole name is in view: no animation, the plain one-line text of before
          _scheduleSync(0);
          return Text(widget.text, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: widget.style);
        }

        _scheduleSync(overflow);
        // in a right-to-left name the rest of the text hides on the left, so moving the text to
        // the right brings its end into view; in a left-to-right one it is the other way round
        final sign = direction == TextDirection.rtl ? 1.0 : -1.0;
        return ClipRect(
          child: SizedBox(
            width: maxWidth,
            height: painter.height,
            child: OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              minWidth: 0,
              maxWidth: double.infinity,
              minHeight: painter.height,
              maxHeight: painter.height,
              child: AnimatedBuilder(
                animation: _controller,
                // built once; a tick only moves the painted text
                child: Text(widget.text, maxLines: 1, softWrap: false, style: widget.style),
                builder: (context, child) => Transform.translate(
                  offset: Offset(sign * (_shift?.value ?? 0) * _overflow, 0),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
