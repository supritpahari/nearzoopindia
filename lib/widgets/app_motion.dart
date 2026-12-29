import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Shared motion language for the whole app: one route transition, one
/// list-entrance stagger and one sheet entrance, all on the same
/// ease-out curve and durations so every screen feels like one product.
///
/// All three respect [MediaQueryData.disableAnimations].

/// Slide-up + fade route transition used app-wide (see `main.dart`).
/// 300 ms ease-out, 24 logical px of travel.
class NearZoopPageTransitionsBuilder extends PageTransitionsBuilder {
  const NearZoopPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      return child;
    }
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.06, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Delayed fade-and-rise entrance for list items. [delay] is the
/// stagger offset from the list start; each item animates over 350 ms
/// ease-out once its delay has elapsed.
class StaggerIn extends StatefulWidget {
  const StaggerIn({super.key, required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double t = CurvedAnimation(
          parent: _controller,
          curve: Curves.easeOut,
        ).value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - t)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Slide-up + fade entrance for bottom sheets and other overlays that
/// appear conditionally. 260 ms ease-out from 48 logical px below.
class SheetSlideIn extends StatelessWidget {
  const SheetSlideIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 48 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
