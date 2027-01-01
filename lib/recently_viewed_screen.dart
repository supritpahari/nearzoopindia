import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'data_service.dart';
import 'home_screen.dart';
import 'offer_detail_screen.dart';
import 'phone_auth_service.dart';
import 'shop_details_screen.dart';
import 'sign_in_screen.dart';
import 'src/recent_views_store.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kTagBeige = Color(0xFFFFEFD2);

/// Recently viewed (design "17 _ Recently viewed"): offers (and
/// shops) the user opened on this phone in the last 30 days, grouped
/// Today / Yesterday / Last week / Earlier, with Clear in the header.
class RecentlyViewedScreen extends StatefulWidget {
  const RecentlyViewedScreen({
    super.key,
    required this.offers,
    required this.fix,
    this.locality = '',
    this.savedIds = const <String>{},
    this.onToggleSave,
    this.signedInPhone,
    this.dataService,
    this.phoneAuthService,
  });

  /// Full catalogue (incl. expired) to resolve viewed offer ids.
  final List<HomeOffer> offers;
  final LatLng fix;
  final String locality;
  final Set<String> savedIds;
  final ValueChanged<HomeOffer>? onToggleSave;
  final String? signedInPhone;
  final NearZoopDataService? dataService;
  final PhoneAuthService? phoneAuthService;

  @override
  State<RecentlyViewedScreen> createState() => _RecentlyViewedScreenState();
}

class _RecentlyViewedScreenState extends State<RecentlyViewedScreen> {
  List<RecentOfferView> _offerViews = <RecentOfferView>[];
  List<RecentShopView> _shopViews = <RecentShopView>[];
  late final Set<String> _savedIds = Set<String>.from(widget.savedIds);
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    trackScreen('recently_viewed');
    _load();
  }

  Future<void> _load() async {
    final List<RecentOfferView> offers = await loadRecentOfferViews();
    final List<RecentShopView> shops = await loadRecentShopViews();
    if (!mounted) return;
    setState(() {
      _offerViews = offers;
      _shopViews = shops;
      _loaded = true;
    });
  }

  Future<void> _clear() async {
    await clearRecentHistory();
    if (!mounted) return;
    setState(() {
      _offerViews = <RecentOfferView>[];
      _shopViews = <RecentShopView>[];
    });
  }

  HomeOffer? _resolveOffer(String id) {
    for (final HomeOffer o in widget.offers) {
      if (o.id == id) return o;
    }
    return null;
  }

  String _dayLabel(DateTime ts, DateTime now) {
    final int days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(ts.year, ts.month, ts.day)).inDays;
    if (days <= 0) return 'TODAY';
    if (days == 1) return 'YESTERDAY';
    if (days <= 7) return 'LAST WEEK';
    return 'EARLIER';
  }

  String _viewedRelative(DateTime ts, DateTime now) {
    final int days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(ts.year, ts.month, ts.day)).inDays;
    if (days <= 0) return 'today';
    if (days == 1) return 'yesterday';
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
    return '${ts.day} ${months[ts.month - 1]}';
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

  Future<void> _openOffer(HomeOffer offer) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OfferDetailScreen(
          offer: offer,
          fix: widget.fix,
          signedInPhone: widget.signedInPhone,
          saved: _savedIds.contains(offer.id),
          onToggleSave: () => _toggleSaved(offer),
          dataService: widget.dataService,
          phoneAuthService: widget.phoneAuthService,
          allOffers: widget.offers,
          onOpenOffer: _openOffer,
          onSeeActiveOffers: () => Navigator.of(context).pop(),
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openShop(RecentShopView view) async {
    HomeOffer? seed;
    for (final HomeOffer o in widget.offers) {
      if (o.id == view.seedOfferId || o.shopName == view.shopName) {
        seed = o;
        break;
      }
    }
    if (seed == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ShopDetailsScreen(
          seedOffer: seed!,
          offers: widget.offers,
          fix: widget.fix,
          locality: widget.locality,
          savedIds: _savedIds,
          onToggleSave: _toggleSaved,
          signedInPhone: widget.signedInPhone,
          dataService: widget.dataService,
          phoneAuthService: widget.phoneAuthService,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final bool hasHistory = _offerViews.isNotEmpty || _shopViews.isNotEmpty;
    return Scaffold(
      backgroundColor: _kCream,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          18 * u,
          insets.top + 12 * u,
          18 * u,
          insets.bottom + 24 * u,
        ),
        children: <Widget>[
          Row(
            children: <Widget>[
              SignInBackButton(
                onTap: () => Navigator.of(context).pop(),
                diameter: 48 * u,
                iconSize: 18 * u,
              ),
              SizedBox(width: 14 * u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Recently viewed',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 24 * u,
                        letterSpacing: -0.5 * u,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 2 * u),
                    Text(
                      'Last 30 days · kept on this phone',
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
              if (hasHistory)
                TapFeedback.link(
                  animate: false,
                  onTap: _clear,
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 15 * u,
                      color: _kInk,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 22 * u),
          if (!_loaded)
            const SizedBox.shrink()
          else if (!hasHistory)
            _empty(u)
          else ...<Widget>[
            ..._offerSections(u),
            if (_shopViews.isNotEmpty) ...<Widget>[
              SizedBox(height: 20 * u),
              _sectionLabel(u, 'SHOPS'),
              SizedBox(height: 10 * u),
              for (final RecentShopView view in _shopViews) ...<Widget>[
                _shopRow(u, view),
                SizedBox(height: 12 * u),
              ],
            ],
          ],
        ],
      ),
    );
  }

  List<Widget> _offerSections(double u) {
    final DateTime now = DateTime.now();
    // Group resolved offers by day label, preserving view order.
    final Map<String, List<RecentOfferView>> groups =
        <String, List<RecentOfferView>>{};
    final List<String> order = <String>[];
    for (final RecentOfferView view in _offerViews) {
      if (_resolveOffer(view.offerId) == null) continue;
      final String label = _dayLabel(view.viewedAt, now);
      if (!groups.containsKey(label)) {
        groups[label] = <RecentOfferView>[];
        order.add(label);
      }
      groups[label]!.add(view);
    }
    final List<Widget> out = <Widget>[];
    for (final String label in order) {
      out.add(_sectionLabel(u, label));
      out.add(SizedBox(height: 10 * u));
      final List<RecentOfferView> views = groups[label]!;
      for (int i = 0; i < views.length; i++) {
        final HomeOffer offer = _resolveOffer(views[i].offerId)!;
        if (i > 0) out.add(SizedBox(height: 12 * u));
        out.add(
          HomeOfferCard(
            u: u,
            offer: offer,
            saved: _savedIds.contains(offer.id),
            selected: false,
            onTap: () => _openOffer(offer),
            onToggleSave: () => _toggleSaved(offer),
          ),
        );
      }
      out.add(SizedBox(height: 20 * u));
    }
    return out;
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

  Widget _shopRow(double u, RecentShopView view) {
    final DateTime now = DateTime.now();
    return TapFeedback.sticker(
      onTap: () => _openShop(view),
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(18 * u),
          border: Border.all(color: _kInk, width: 2 * u),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _kInk,
              offset: Offset(3 * u, 3 * u),
              blurRadius: 0,
            ),
          ],
        ),
        padding: EdgeInsets.all(14 * u),
        child: Row(
          children: <Widget>[
            Container(
              width: 48 * u,
              height: 48 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _kTagBeige,
                borderRadius: BorderRadius.circular(14 * u),
              ),
              child: Icon(Icons.storefront, size: 22 * u, color: _kInk),
            ),
            SizedBox(width: 14 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    view.shopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 16 * u,
                      color: _kInk,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    'Viewed ${_viewedRelative(view.viewedAt, now)} · '
                    '${_distanceLabel(view.distanceKm)}',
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
            Icon(Icons.chevron_right, size: 20 * u, color: _kMuted),
          ],
        ),
      ),
    );
  }

  Widget _empty(double u) {
    return Padding(
      padding: EdgeInsets.only(top: 48 * u),
      child: Column(
        children: <Widget>[
          Icon(Icons.history, size: 44 * u, color: _kMuted),
          SizedBox(height: 14 * u),
          Text(
            'Nothing viewed yet',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 22 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          Text(
            'Offers you open will show up here for 30 days.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
              fontSize: 14.5 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
        ],
      ),
    );
  }
}
