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
const Color _kRankGrey = Color(0xFF9A8F7A);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kBookmarkBg = Color(0xFFFFEFD2);

/// Trending near you (design): live offers within the radius
/// ranked by views + saves from the feed mirror. Counts are the
/// mirror's lifetime counters, so the subtitle says "ranked by
/// views and saves" without a time window we can't prove.
class TrendingScreen extends StatefulWidget {
  const TrendingScreen({
    super.key,
    required this.offers,
    required this.savedIds,
    required this.radiusKm,
    required this.locality,
    this.onToggleSave,
    this.onOpenOffer,
  });

  final List<HomeOffer> offers;
  final Set<String> savedIds;
  final double radiusKm;
  final String locality;
  final ValueChanged<HomeOffer>? onToggleSave;
  final ValueChanged<HomeOffer>? onOpenOffer;

  @override
  State<TrendingScreen> createState() => _TrendingScreenState();
}

class _TrendingScreenState extends State<TrendingScreen> {
  @override
  void initState() {
    super.initState();
    trackScreen('trending');
  }

  late final Set<String> _savedIds = Set<String>.from(widget.savedIds);

  List<HomeOffer> get _ranked {
    final List<HomeOffer> list =
        widget.offers
            .where(
              (HomeOffer o) => !o.expired && o.distanceKm <= widget.radiusKm,
            )
            .toList()
          ..sort((HomeOffer a, HomeOffer b) {
            final int scoreCmp = (b.views + b.saves * 3).compareTo(
              a.views + a.saves * 3,
            );
            return scoreCmp != 0
                ? scoreCmp
                : a.distanceKm.compareTo(b.distanceKm);
          });
    return list.take(10).toList();
  }

  String get _radiusLabel {
    final double km = widget.radiusKm;
    final String v = km % 1 == 0
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1);
    return '$v km';
  }

  String _distanceLabel(double km) =>
      km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

  void _toggleSaved(HomeOffer offer) {
    setState(() {
      if (_savedIds.contains(offer.id)) {
        _savedIds.remove(offer.id);
      } else {
        _savedIds.add(offer.id);
      }
    });
    widget.onToggleSave?.call(offer);
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final List<HomeOffer> ranked = _ranked;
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
            'Trending near you',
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
            'Ranked by views and saves from people within $_radiusLabel'
            '${widget.locality.isNotEmpty ? ' of ${widget.locality}' : ''}.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 15 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 20 * u),
          if (ranked.isEmpty)
            Text(
              'Nothing trending within $_radiusLabel right now.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 15 * u,
                color: _kMuted,
              ),
            )
          else
            for (int i = 0; i < ranked.length; i++) ...<Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 34 * u,
                    child: Padding(
                      padding: EdgeInsets.only(top: 14 * u),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w900,
                          fontSize: 30 * u,
                          color: i == 0 ? _kOrange : _kRankGrey,
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: _card(u, ranked[i])),
                ],
              ),
              SizedBox(height: 8 * u),
              Padding(
                padding: EdgeInsets.only(left: 42 * u),
                child: Text(
                  '${ranked[i].views} VIEWS  ·  ${ranked[i].saves} SAVES',
                  style: TextStyle(
                    fontFamily: 'IBMPlexMono',
                    fontWeight: FontWeight.w500,
                    fontSize: 12 * u,
                    letterSpacing: 1.2 * u,
                    color: _kMuted,
                  ),
                ),
              ),
              SizedBox(height: 16 * u),
            ],
        ],
      ),
    );
  }

  Widget _card(double u, HomeOffer offer) {
    final bool saved = _savedIds.contains(offer.id);
    return TapFeedback.sticker(
      onTap: () => widget.onOpenOffer?.call(offer),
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
        padding: EdgeInsets.all(12 * u),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 84 * u,
              height: 96 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: offer.tileColor,
                borderRadius: BorderRadius.circular(16 * u),
                border: Border.all(color: _kInk, width: 1.8 * u),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    offer.tileLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w900,
                      fontSize: offer.tileLabel.length > 4 ? 19 * u : 24 * u,
                      color: offer.tileForeground,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    offer.tileSub,
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontWeight: FontWeight.w500,
                      fontSize: 10.5 * u,
                      letterSpacing: 1.2 * u,
                      color: offer.tileForeground,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 13 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          offer.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 16.5 * u,
                            height: 1.2,
                            color: _kInk,
                          ),
                        ),
                      ),
                      SizedBox(width: 8 * u),
                      TapFeedback.pill(
                        onTap: () => _toggleSaved(offer),
                        child: Container(
                          width: 36 * u,
                          height: 36 * u,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: saved ? _kBookmarkBg : _kWhite,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            saved ? Icons.bookmark : Icons.bookmark_border,
                            size: 19 * u,
                            color: saved ? _kOrange : _kMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4 * u),
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.storefront_outlined,
                        size: 15 * u,
                        color: _kMuted,
                      ),
                      SizedBox(width: 5 * u),
                      Expanded(
                        child: Text(
                          offer.shopName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w500,
                            fontSize: 13.5 * u,
                            color: _kMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8 * u),
                  Wrap(
                    spacing: 8 * u,
                    runSpacing: 6 * u,
                    children: <Widget>[
                      _chip(
                        u,
                        Icons.location_on_outlined,
                        _distanceLabel(offer.distanceKm),
                      ),
                      _chip(
                        u,
                        Icons.schedule,
                        offer.endsLabel
                            .replaceFirst('Ends ', '')
                            .replaceFirst('·', '·'),
                        orange: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(double u, IconData icon, String label, {bool orange = false}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10 * u, vertical: 5 * u),
      decoration: BoxDecoration(
        color: _kTagBeige,
        borderRadius: BorderRadius.circular(999 * u),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            icon,
            size: 13 * u,
            color: orange ? const Color(0xFFDD6B00) : _kInk,
          ),
          SizedBox(width: 4 * u),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: 12.5 * u,
              color: orange ? const Color(0xFFDD6B00) : _kInk,
            ),
          ),
        ],
      ),
    );
  }
}
