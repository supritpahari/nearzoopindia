import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../src/locality_search.dart';
import 'app_motion.dart';
import 'tap_feedback.dart';

enum _LocalityStatus { idle, searching, error }

/// Manual locality picker — a proper bottom sheet over Nominatim
/// (OpenStreetMap, keyless), mirroring the web's picker in
/// `Locate.tsx`: ≥3 chars, 650 ms debounce, latest response wins,
/// "Searching…" / "Search failed — check your connection." /
/// "No matches. Try a nearby town or a PIN code." states, results
/// with a bold primary + muted secondary, and the OSM fine print.
/// Picking a hit hands its coordinates to the parent (map fix).
class LocalitySheet extends StatefulWidget {
  const LocalitySheet({
    super.key,
    required this.u,
    required this.searcher,
    required this.onSelect,
    required this.onClose,
  });

  final double Function(double) u;
  final LocalitySearcher searcher;
  final ValueChanged<LocalityHit> onSelect;
  final VoidCallback onClose;

  @override
  State<LocalitySheet> createState() => _LocalitySheetState();
}

class _LocalitySheetState extends State<LocalitySheet> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  _LocalityStatus _status = _LocalityStatus.idle;
  // null = nothing searched yet; [] = searched, found nothing.
  List<LocalityHit>? _results;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _applyQuery(String value) {
    final String q = value.trim();
    if (q.length < 3) {
      _debounce?.cancel();
      setState(() {
        _results = null;
        _status = _LocalityStatus.idle;
      });
      return;
    }
    setState(() => _status = _LocalityStatus.searching);
    final int seq = ++_seq;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 650), () async {
      try {
        final List<LocalityHit> hits = await widget.searcher(q);
        if (!mounted || seq != _seq) return;
        setState(() {
          _results = hits;
          _status = _LocalityStatus.idle;
        });
      } catch (_) {
        if (!mounted || seq != _seq) return;
        setState(() => _status = _LocalityStatus.error);
      }
    });
  }

  void _clear() {
    _controller.clear();
    _applyQuery('');
  }

  @override
  Widget build(BuildContext context) {
    final double Function(double) u = widget.u;
    final String query = _controller.text;
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onClose,
        child: Container(
          color: const Color(0x991B1A17),
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            onTap: () {},
            child: SheetSlideIn(
              child: Container(
                height: u(1380),
                padding: EdgeInsets.fromLTRB(u(56), u(28), u(56), u(44)),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E0),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(u(56)),
                    topRight: Radius.circular(u(56)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag handle.
                    Center(
                      child: Container(
                        width: u(120),
                        height: u(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD8CDB4),
                          borderRadius: BorderRadius.circular(u(7)),
                        ),
                      ),
                    ),
                    SizedBox(height: u(36)),
                    Text(
                      'Choose a locality',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: u(68),
                        color: const Color(0xFF1B1A17),
                      ),
                    ),
                    SizedBox(height: u(40)),
                    Container(
                      height: u(130),
                      padding: EdgeInsets.symmetric(horizontal: u(32)),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        border: Border.all(
                          color: const Color(0xFF1B1A17),
                          width: u(5),
                        ),
                        borderRadius: BorderRadius.circular(u(28)),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SearchIcon(
                            size: u(46),
                            color: const Color(0xFF6A6152),
                          ),
                          SizedBox(width: u(20)),
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              onChanged: _applyQuery,
                              // Dense, zero-padding, single-height line
                              // box: the text glyphs centre on the row
                              // (and thus on the icon) instead of
                              // sitting low under the decorator's
                              // default padding/leading.
                              strutStyle: StrutStyle(
                                fontSize: u(46),
                                height: 1.0,
                                forceStrutHeight: true,
                              ),
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w600,
                                fontSize: u(46),
                                height: 1.0,
                                color: const Color(0xFF1B1A17),
                              ),
                              decoration: InputDecoration(
                                hintText: 'Locality, city or PIN code',
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                                hintStyle: TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w500,
                                  fontSize: u(46),
                                  height: 1.0,
                                  color: const Color(0xFFB4A88F),
                                ),
                              ),
                            ),
                          ),
                          if (query.isNotEmpty)
                            TapFeedback.pill(
                              onTap: _clear,
                              child: Padding(
                                padding: EdgeInsets.all(u(10)),
                                child: Icon(
                                  Icons.close,
                                  size: u(40),
                                  color: const Color(0xFF6A6152),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(height: u(28)),
                    Expanded(
                      child: ListView(
                        children: [
                          if (_status == _LocalityStatus.searching)
                            _statusLine(u, 'Searching…'),
                          if (_status == _LocalityStatus.error)
                            _statusLine(
                              u,
                              'Search failed — check your connection.',
                            ),
                          if (_status == _LocalityStatus.idle &&
                              _results != null &&
                              _results!.isEmpty)
                            _statusLine(
                              u,
                              'No matches. Try a nearby town or a PIN code.',
                            ),
                          if (_results != null)
                            for (final LocalityHit hit in _results!)
                              TapFeedback.link(
                                onTap: () => widget.onSelect(hit),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    vertical: u(26),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.place_outlined,
                                        size: u(46),
                                        color: const Color(0xFFFF4B2B),
                                      ),
                                      SizedBox(width: u(22)),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              hit.primary,
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontWeight: FontWeight.w700,
                                                fontSize: u(48),
                                                color: const Color(0xFF1B1A17),
                                              ),
                                            ),
                                            if (hit.secondary.isNotEmpty)
                                              Text(
                                                hit.secondary,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontWeight: FontWeight.w400,
                                                  fontSize: u(38),
                                                  height: 1.3,
                                                  color: const Color(
                                                    0xFF6A6152,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                    SizedBox(height: u(24)),
                    Text(
                      'Place data © OpenStreetMap contributors.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w400,
                        fontSize: u(36),
                        color: const Color(0xFF6A6152),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusLine(double Function(double) u, String text) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: u(28)),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w500,
          fontSize: u(42),
          color: const Color(0xFF6A6152),
        ),
      ),
    );
  }
}

class SearchIcon extends StatelessWidget {
  const SearchIcon({super.key, required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(size, size), painter: SearchPainter(color));
  }
}

class SearchPainter extends CustomPainter {
  const SearchPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.095
      ..strokeCap = StrokeCap.round;
    final Offset c = Offset(size.width * 0.42, size.height * 0.42);
    canvas.drawCircle(c, size.width * 0.28, paint);
    canvas.drawLine(
      c + Offset(size.width * 0.21, size.height * 0.21),
      Offset(size.width * 0.88, size.height * 0.88),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
