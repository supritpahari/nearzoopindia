import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Tactile "sticker press" feedback shared by every tappable element.
///
/// On touch down the target sinks slightly into its hard ink shadow and scales
/// down; on release it springs back. Light haptic impact accompanies the press
/// where supported. Respects [MediaQueryData.disableAnimations].
///
/// Set [animate] to false for elements that must stay clickable but show
/// no press movement at all (e.g. the splash status strip): the tap
/// still fires, with no sink, scale, or haptic.
class TapFeedback extends StatefulWidget {
  const TapFeedback({
    super.key,
    required this.child,
    this.onTap,
    this.pressScale = 0.96,
    this.sinkX = 1.5,
    this.sinkY = 1.5,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.haptic = true,
    this.animate = true,
  });

  /// Sticker cards: sink down-right into their hard offset shadow.
  const TapFeedback.sticker({
    super.key,
    required this.child,
    this.onTap,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.haptic = true,
    this.animate = true,
  }) : pressScale = 0.965,
       sinkX = 2,
       sinkY = 2;

  /// Text links: a lighter press with a 1dp sink.
  const TapFeedback.link({
    super.key,
    required this.child,
    this.onTap,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.haptic = true,
    this.animate = true,
  }) : pressScale = 0.97,
       sinkX = 0,
       sinkY = 1;

  /// Small pills / dots: a quick pop without shifting position.
  const TapFeedback.pill({
    super.key,
    required this.child,
    this.onTap,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.haptic = true,
    this.animate = true,
  }) : pressScale = 0.86,
       sinkX = 0,
       sinkY = 0;

  final Widget child;
  final VoidCallback? onTap;
  final double pressScale;
  final double sinkX;
  final double sinkY;
  final AlignmentGeometry alignment;
  final HitTestBehavior behavior;
  final bool haptic;

  /// Whether a press animates (sink/scale + haptic). When false the
  /// tap still fires [onTap] but nothing moves and nothing buzzes.
  final bool animate;

  @override
  State<TapFeedback> createState() => _TapFeedbackState();
}

class _TapFeedbackState extends State<TapFeedback>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 80),
    reverseDuration: const Duration(milliseconds: 160),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDown(_) {
    if (widget.haptic) {
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    }
    _controller.forward();
  }

  void _onUp(TapUpDetails _) {
    _controller.reverse();
  }

  void _onCancel() {
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    // Opted out of press animation: still tappable, but perfectly
    // still (no sink/scale transform, no haptic).
    if (!widget.animate) {
      return GestureDetector(
        behavior: widget.behavior,
        onTap: widget.onTap,
        child: widget.child,
      );
    }

    final bool reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return GestureDetector(
      behavior: widget.behavior,
      onTap: widget.onTap,
      onTapDown: reduceMotion ? null : _onDown,
      onTapUp: reduceMotion ? null : _onUp,
      onTapCancel: reduceMotion ? null : _onCancel,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final double t = _controller.value;
          final double scale = 1 - (1 - widget.pressScale) * t;
          return Transform.translate(
            offset: Offset(widget.sinkX * t, widget.sinkY * t),
            child: Transform.scale(
              scale: scale,
              alignment: widget.alignment,
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}
