import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Rendered pin art: PNG bytes, its logical display size, and the
/// normalized anchor (the tail tip) for the map marker.
class MapPinArt {
  const MapPinArt({
    required this.bytes,
    required this.logicalSize,
    required this.anchor,
  });

  final Uint8List bytes;
  final Size logicalSize;
  final Offset anchor;
}

/// Renders the offer price chip drawn on the map as a bitmap marker.
///
/// The chip is a compact coloured sticker (the offer's own tile colour
/// with its matching foreground text), an ink outline, a soft map
/// shadow, and a small tail whose tip is the anchor point. Rendered at
/// [_scale] for crispness; the returned PNG is fed to
/// `BitmapDescriptor.bytes` at the logical size.
class MapPinBitmap {
  const MapPinBitmap._();

  static const double _scale = 3;

  /// Logical size of the marker's anchor box (bubble + tail + shadow
  /// padding). The tail tip sits at the bottom centre.
  static Size logicalSizeFor(String label, {bool selected = false}) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: label, style: _textStyle(selected)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final double font = selected ? 16 : 15;
    final double padX = 11;
    final double padY = 6.5;
    final double bubbleW = tp.width + padX * 2;
    final double bubbleH = font + padY * 2 + 2;
    const double tailH = 7;
    const double shadowPad = 7;
    return Size(bubbleW + shadowPad * 2, bubbleH + tailH + shadowPad * 2);
  }

  static TextStyle _textStyle(bool selected) => TextStyle(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w900,
    fontSize: (selected ? 16 : 15) * _scale,
    height: 1.0,
  );

  /// Draws the chip into a PNG.
  static Future<MapPinArt> render({
    required String label,
    required Color color,
    required Color foreground,
    bool selected = false,
  }) async {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: label,
        style: _textStyle(selected).copyWith(color: foreground),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final double font = (selected ? 16 : 15) * _scale;
    final double padX = 11 * _scale;
    final double padY = 6.5 * _scale;
    final double radius = 13 * _scale;
    final double border = 1.7 * _scale;
    final double tailW = 12 * _scale;
    final double tailH = 8 * _scale;
    final double shadowPad = 7 * _scale;

    final double bubbleW = tp.width + padX * 2;
    final double bubbleH = font + padY * 2;
    final double canvasW = bubbleW + shadowPad * 2;
    final double canvasH = bubbleH + tailH + shadowPad * 2;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);

    // Bubble rect (shadow padding around it; extra room below for tail).
    final Rect bubble = Rect.fromLTWH(shadowPad, shadowPad, bubbleW, bubbleH);
    final RRect rrect = RRect.fromRectAndRadius(
      bubble,
      Radius.circular(radius),
    );

    final double cx = bubble.center.dx;
    final double tailTop = bubble.bottom - border;

    // Hard ink shadow, same sticker language as every card and chip
    // in the app (drawShadow hangs in the Flutter test canvas).
    final Paint shadow = Paint()..color = const Color(0xFF1B1A17);
    final RRect shadowRect = rrect.shift(Offset(1.5 * _scale, 2 * _scale));
    final Path shadowTail = Path()
      ..moveTo(cx - tailW / 2 + 1.5 * _scale, tailTop + 2 * _scale)
      ..lineTo(cx + 1.5 * _scale, bubble.bottom + tailH + 2 * _scale)
      ..lineTo(cx + tailW / 2 + 1.5 * _scale, tailTop + 2 * _scale)
      ..close();
    canvas.drawPath(shadowTail, shadow);
    canvas.drawRRect(shadowRect, shadow);

    // Tail (behind the bubble's bottom edge so the join is seamless).
    final Path tail = Path()
      ..moveTo(cx - tailW / 2, tailTop)
      ..lineTo(cx, bubble.bottom + tailH)
      ..lineTo(cx + tailW / 2, tailTop)
      ..close();
    final Paint fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(tail, fill);

    // Bubble fill.
    canvas.drawRRect(rrect, fill);

    // Ink outline around the bubble (full) and the two tail sides only.
    final Paint stroke = Paint()
      ..color = const Color(0xFF1B1A17)
      ..style = PaintingStyle.stroke
      ..strokeWidth = border
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(rrect, stroke);
    final Path tailSides = Path()
      ..moveTo(cx - tailW / 2, tailTop + border / 2)
      ..lineTo(cx, bubble.bottom + tailH - border / 2)
      ..lineTo(cx + tailW / 2, tailTop + border / 2);
    canvas.drawPath(tailSides, stroke);

    // Label.
    tp.paint(
      canvas,
      Offset(
        bubble.left + (bubbleW - tp.width) / 2,
        bubble.top + (bubbleH - tp.height) / 2,
      ),
    );

    final ui.Image image = await recorder.endRecording().toImage(
      canvasW.ceil(),
      canvasH.ceil(),
    );
    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    final double tailTipY = shadowPad + bubbleH + tailH;
    return MapPinArt(
      bytes: data!.buffer.asUint8List(),
      logicalSize: Size(canvasW / _scale, canvasH / _scale),
      anchor: Offset(0.5, tailTipY / canvasH),
    );
  }
}
