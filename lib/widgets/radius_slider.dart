import 'package:flutter/widgets.dart';

/// Sticker-style radius slider shared by the location-selection and
/// change-location screens: a white track with an ink border, an orange
/// fill up to the thumb and a white thumb with an ink border.
///
/// Geometry is inset by the thumb radius on both sides: the track spans
/// the inset box and the thumb centre travels exactly between the two
/// inset edges, so at 0% and 100% the thumb sits fully inside the
/// slider's bounds — aligned with the column the slider lives in and
/// with the min/max labels under each end — instead of hanging off
/// the edges.
class RadiusSlider extends StatelessWidget {
  const RadiusSlider({
    super.key,
    required this.progress,
    required this.onChanged,
  });

  final double progress;
  final ValueChanged<double> onChanged;

  double _progressFromDx(double dx, double width, double height) {
    final double inset = height * 0.92 / 2;
    final double travel = width - 2 * inset;
    if (travel <= 0) return 0;
    return ((dx - inset) / travel).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (TapDownDetails d) => onChanged(
        _progressFromDx(
          d.localPosition.dx,
          context.size!.width,
          context.size!.height,
        ),
      ),
      onPanUpdate: (DragUpdateDetails d) => onChanged(
        _progressFromDx(
          d.localPosition.dx,
          context.size!.width,
          context.size!.height,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double w = constraints.maxWidth;
          final double h = constraints.maxHeight;
          final double cy = h / 2;
          final double thumbD = h * 0.92;
          final double inset = thumbD / 2;
          final double travel = w - 2 * inset;
          final double cx = inset + travel * progress.clamp(0.0, 1.0);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: inset,
                top: cy - h * 0.1,
                width: travel,
                height: h * 0.2,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    border: Border.all(
                      color: const Color(0xFF1B1A17),
                      width: h * 0.035,
                    ),
                    borderRadius: BorderRadius.circular(h * 0.1),
                  ),
                ),
              ),
              Positioned(
                left: inset,
                top: cy - h * 0.08,
                width: cx - inset,
                height: h * 0.16,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF4B2B),
                    borderRadius: BorderRadius.circular(h * 0.08),
                  ),
                ),
              ),
              Positioned(
                left: cx - thumbD / 2 + h * 0.03,
                top: cy - thumbD / 2 + h * 0.05,
                width: thumbD,
                height: thumbD,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1A17),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Positioned(
                left: cx - thumbD / 2,
                top: cy - thumbD / 2,
                width: thumbD,
                height: thumbD,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    border: Border.all(
                      color: const Color(0xFF1B1A17),
                      width: h * 0.04,
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
