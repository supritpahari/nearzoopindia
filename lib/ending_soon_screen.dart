import 'src/analytics.dart';

import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kUrgentBg = Color(0xFFFFEFD2);

/// Ending soon (design): live offers grouped by exact end time —
/// TODAY / WITHIN 3 DAYS / THIS WEEK — earliest first. Ended
/// offers drop off automatically (they're filtered out here).
class EndingSoonScreen extends StatelessWidget {
  static bool _tracked = false;
  const EndingSoonScreen({
    super.key,
    required this.offers,
    this.now,
    this.onOpenOffer,
  });

  final List<HomeOffer> offers;
  final DateTime? now;
  final ValueChanged<HomeOffer>? onOpenOffer;

  String _distanceLabel(double km) =>
      km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

  String _timeLabel(DateTime end) {
    final int h24 = end.hour;
    final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final String ampm = h24 >= 12 ? 'PM' : 'AM';
    return '$h12:${end.minute.toString().padLeft(2, '0')} $ampm';
  }

  String _dateLabel(DateTime end) {
    const List<String> days = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${days[end.weekday - 1]} ${end.day} ${months[end.month - 1]}, ${_timeLabel(end)}';
  }

  @override
  Widget build(BuildContext context) {
    if (!_tracked) {
      _tracked = true;
      trackScreen('ending_soon');
    }
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final DateTime nowAt = now ?? DateTime.now();

    final List<(HomeOffer, DateTime)> dated = <(HomeOffer, DateTime)>[];
    for (final HomeOffer o in offers) {
      if (o.expired || o.endsAtIso == null) continue;
      final DateTime? end = DateTime.tryParse(o.endsAtIso!)?.toLocal();
      if (end == null || !end.isAfter(nowAt)) continue;
      dated.add((o, end));
    }
    dated.sort((a, b) => a.$2.compareTo(b.$2));

    final DateTime todayStart = DateTime(nowAt.year, nowAt.month, nowAt.day);
    final List<(HomeOffer, DateTime)> today = dated
        .where((e) => e.$2.isBefore(todayStart.add(const Duration(days: 1))))
        .toList();
    final List<(HomeOffer, DateTime)> within3 = dated
        .where(
          (e) =>
              !e.$2.isBefore(todayStart.add(const Duration(days: 1))) &&
              e.$2.isBefore(todayStart.add(const Duration(days: 3))),
        )
        .toList();
    final List<(HomeOffer, DateTime)> thisWeek = dated
        .where(
          (e) =>
              !e.$2.isBefore(todayStart.add(const Duration(days: 3))) &&
              e.$2.isBefore(todayStart.add(const Duration(days: 7))),
        )
        .toList();

    return Scaffold(
      backgroundColor: _kCream,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          18 * u,
          insets.top + 12 * u,
          18 * u,
          insets.bottom + 28 * u,
        ),
        children: <Widget>[
          Row(
            children: <Widget>[
              SignInBackButton(
                onTap: () => Navigator.of(context).pop(),
                diameter: 48 * u,
                iconSize: 18 * u,
              ),
            ],
          ),
          SizedBox(height: 14 * u),
          Text(
            'Ending soon',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 32 * u,
              letterSpacing: -0.6 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          Text(
            'Exact end times, as set by each shop. Ended offers drop off automatically.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 15 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 20 * u),
          if (dated.isEmpty)
            Text(
              'Nothing is ending in the next 7 days.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 15 * u,
                color: _kMuted,
              ),
            )
          else ...<Widget>[
            if (today.isNotEmpty) ...<Widget>[
              _sectionLabel(u, 'TODAY'),
              SizedBox(height: 10 * u),
              for (int i = 0; i < today.length; i++) ...<Widget>[
                if (i > 0) SizedBox(height: 12 * u),
                _card(u, today[i].$1, today[i].$2, urgent: true),
              ],
              SizedBox(height: 20 * u),
            ],
            if (within3.isNotEmpty) ...<Widget>[
              _sectionLabel(u, 'WITHIN 3 DAYS'),
              SizedBox(height: 10 * u),
              for (int i = 0; i < within3.length; i++) ...<Widget>[
                if (i > 0) SizedBox(height: 12 * u),
                _card(u, within3[i].$1, within3[i].$2, urgent: false),
              ],
              SizedBox(height: 20 * u),
            ],
            if (thisWeek.isNotEmpty) ...<Widget>[
              _sectionLabel(u, 'THIS WEEK'),
              SizedBox(height: 10 * u),
              for (int i = 0; i < thisWeek.length; i++) ...<Widget>[
                if (i > 0) SizedBox(height: 12 * u),
                _card(u, thisWeek[i].$1, thisWeek[i].$2, urgent: false),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Widget _card(
    double u,
    HomeOffer offer,
    DateTime end, {
    required bool urgent,
  }) {
    return TapFeedback.sticker(
      onTap: () => onOpenOffer?.call(offer),
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(20 * u),
          border: Border.all(color: _kInk, width: 2.2 * u),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _kInk,
              offset: Offset(3 * u, 3 * u),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 118 * u,
              padding: EdgeInsets.all(14 * u),
              decoration: BoxDecoration(
                color: urgent ? _kOrange : _kUrgentBg,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(18 * u),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    'ENDS',
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontWeight: FontWeight.w500,
                      fontSize: 11 * u,
                      letterSpacing: 1.4 * u,
                      color: urgent ? _kWhite.withValues(alpha: 0.85) : _kMuted,
                    ),
                  ),
                  SizedBox(height: 4 * u),
                  Text(
                    urgent ? _timeLabel(end) : _dateLabel(end),
                    maxLines: 3,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: urgent ? FontWeight.w900 : FontWeight.w800,
                      fontSize: urgent ? 22 * u : 16.5 * u,
                      height: 1.15,
                      color: urgent ? _kWhite : _kInk,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(16 * u),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      offer.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 16.5 * u,
                        height: 1.25,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 4 * u),
                    Text(
                      '${offer.shopName} · ${_distanceLabel(offer.distanceKm)}',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5 * u,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(double u, String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'IBMPlexMono',
        fontWeight: FontWeight.w500,
        fontSize: 12 * u,
        letterSpacing: 1.6 * u,
        color: _kMuted,
      ),
    );
  }
}
