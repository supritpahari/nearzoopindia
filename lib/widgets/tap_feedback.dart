import 'package:material_ui/material_ui.dart';

/// Tappable wrapper with Flutter's **default** Material press
/// feedback (InkWell ripple) — no custom sink/scale animation.
///
/// [sticker]/[link]/[pill] are kept as named conveniences so call
/// sites read the same as before; all three now share the default
/// ripple. Set [animate] to false for elements that must stay
/// clickable but show no ripple at all (e.g. the splash status
/// strip): the tap still fires.
class TapFeedback extends StatelessWidget {
  const TapFeedback({
    super.key,
    required this.child,
    this.onTap,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.animate = true,
  });

  /// Sticker cards.
  const TapFeedback.sticker({
    super.key,
    required this.child,
    this.onTap,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.animate = true,
  });

  /// Text links.
  const TapFeedback.link({
    super.key,
    required this.child,
    this.onTap,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.animate = true,
  });

  /// Small pills / dots.
  const TapFeedback.pill({
    super.key,
    required this.child,
    this.onTap,
    this.alignment = Alignment.center,
    this.behavior = HitTestBehavior.opaque,
    this.animate = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final AlignmentGeometry alignment;
  final HitTestBehavior behavior;

  /// Whether a press shows the default ripple. When false the tap
  /// still fires [onTap] but nothing ripples.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    if (!animate) {
      return GestureDetector(behavior: behavior, onTap: onTap, child: child);
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: child,
      ),
    );
  }
}
