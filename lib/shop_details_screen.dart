import 'src/analytics.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data_service.dart';
import 'home_screen.dart';
import 'offer_detail_screen.dart';
import 'phone_auth_service.dart';
import 'sign_in_screen.dart';
import 'src/recent_views_store.dart';
import 'widgets/cached_app_image.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kGreen = Color(0xFF1E9E5A);
const Color _kGreenBg = Color(0xFFDFF3E6);

/// Business details — "8 _ Business details": shop-front hero, status
/// pills, name/address, Directions/Call/Follow actions, the shop's
/// live offers, and a Details card (hours, phone, location).
///
/// Data comes from the public `shops/{uid}` doc (fetched via
/// [NearZoopDataService.fetchShopDetails]); until/if that loads, the
/// seed offer's fields (name, category, photo, distance) are used so
/// the screen is never blank. Fields the shop hasn't set (address,
/// phone when hidden, hours) simply don't render rows.
class ShopDetailsScreen extends StatefulWidget {
  const ShopDetailsScreen({
    super.key,
    required this.seedOffer,
    required this.offers,
    required this.fix,
    this.locality = '',
    this.savedIds = const <String>{},
    this.onToggleSave,
    this.signedInPhone,
    this.dataService,
    this.phoneAuthService,
  });

  /// An offer from this shop — identity/photo/distance fallback.
  final HomeOffer seedOffer;

  /// All catalogue offers; this shop's live ones are filtered here.
  final List<HomeOffer> offers;
  final LatLng fix;
  final String locality;
  final Set<String> savedIds;
  final ValueChanged<HomeOffer>? onToggleSave;
  final String? signedInPhone;
  final NearZoopDataService? dataService;
  final PhoneAuthService? phoneAuthService;

  @override
  State<ShopDetailsScreen> createState() => _ShopDetailsScreenState();
}

class _ShopDetailsScreenState extends State<ShopDetailsScreen> {
  ShopDetails? _shop;
  late final Set<String> _savedIds = Set<String>.from(widget.savedIds);

  HomeOffer get _seed => widget.seedOffer;

  String get _shopName => _shop?.name ?? _seed.shopName;
  String? get _category => _shop?.category ?? _seed.category;
  String? get _photo => _shop?.photoUrl ?? _seed.shopPhotoUrl;
  bool get _signedIn => (widget.signedInPhone ?? '').isNotEmpty;
  bool _following = false;

  LatLng get _shopLatLng {
    final double? shopLat = _shop?.lat;
    final double? shopLng = _shop?.lng;
    if (shopLat != null && shopLng != null) {
      return LatLng(shopLat, shopLng);
    }
    final double lat = widget.fix.latitude + _seed.offsetKm.dy / 111.32;
    final double lng =
        widget.fix.longitude +
        _seed.offsetKm.dx /
            (111.32 *
                math.max(math.cos(widget.fix.latitude * math.pi / 180), 0.01));
    return LatLng(lat, lng);
  }

  double get _distanceKm {
    final ShopDetails? shop = _shop;
    if (shop?.lat != null && shop?.lng != null) {
      return haversineKm(
        widget.fix.latitude,
        widget.fix.longitude,
        shop!.lat!,
        shop.lng!,
      );
    }
    return _seed.distanceKm;
  }

  String get _distanceLabel => _distanceKm < 1
      ? '${(_distanceKm * 1000).round()} m'
      : '${_distanceKm.toStringAsFixed(1)} km';

  List<HomeOffer> get _liveOffers {
    final List<HomeOffer> list =
        widget.offers
            .where((HomeOffer o) => o.shopName == _seed.shopName && !o.expired)
            .toList()
          ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return list;
  }

  @override
  void initState() {
    super.initState();
    trackScreen('shop_details');
    // Record for Recently viewed's Shops section.
    unawaited(
      recordShopView(
        shopName: _seed.shopName,
        seedOfferId: _seed.id,
        distanceKm: _seed.distanceKm,
      ),
    );
    _loadShop();
  }

  Future<void> _loadShop() async {
    NearZoopDataService? service = widget.dataService;
    if (service == null) {
      try {
        service = NearZoopDataService();
      } catch (_) {
        return;
      }
    }
    final ShopDetails? shop = await service.fetchShopDetails(_seed.shopUid);
    if (!mounted || shop == null) return;
    setState(() => _shop = shop);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  Future<void> _openDirections() async {
    final LatLng dest = _shopLatLng;
    final Uri url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${dest.latitude},${dest.longitude}',
    );
    final bool ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _snack('Directions are unavailable right now.');
  }

  Future<void> _callShop() async {
    final String? phone = _shop?.phone;
    if (phone == null || phone.isEmpty) {
      _snack('This shop hasn’t listed a phone number.');
      return;
    }
    final bool ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && mounted) _snack('Could not start the call.');
  }

  Future<void> _follow() async {
    if (!_signedIn) {
      final bool? ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => SignInScreen(
            phoneAuthService: widget.phoneAuthService,
            title: 'Sign in to follow $_shopName',
            subtitle:
                'Sign in to follow $_shopName and get notified about its new offers.',
          ),
        ),
      );
      if (ok != true || !mounted) return;
    }
    if (_seed.shopUid.isEmpty) {
      _snack('Following isn’t available for this shop yet.');
      return;
    }
    try {
      final NearZoopDataService service =
          widget.dataService ?? NearZoopDataService();
      if (_following) {
        track('shop_unfollowed', <String, Object?>{'shop_uid': _seed.shopUid});
        await service.unfollowShop(_seed.shopUid);
        if (!mounted) return;
        setState(() => _following = false);
        _snack('Unfollowed $_shopName.');
      } else {
        track('shop_followed', <String, Object?>{'shop_uid': _seed.shopUid});
        await service.followShop(
          shopUid: _seed.shopUid,
          shopName: _shopName,
          category: _category,
          photoUrl: _photo,
        );
        if (!mounted) return;
        setState(() => _following = true);
        _snack('Following $_shopName — we’ll tell you when it posts.');
      }
    } catch (_) {
      if (!mounted) return;
      _snack('Couldn’t update following. Try again.');
    }
  }

  Future<void> _share() async {
    await Clipboard.setData(ClipboardData(text: '$_shopName — via NearZoop'));
    if (!mounted) return;
    _snack('Shop details copied.');
  }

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
          onOpenShop: null,
          allOffers: widget.offers,
          onOpenOffer: _openOffer,
          onSeeActiveOffers: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  String _formatPhone(String raw) {
    final String digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final String national = digits.length > 10
        ? digits.substring(digits.length - 10)
        : digits;
    if (national.length == 10) {
      return '+91 ${national.substring(0, 5)} ${national.substring(5)}';
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kCream,
      body: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          _hero(u, insets),
          Padding(
            padding: EdgeInsets.fromLTRB(18 * u, 16 * u, 18 * u, 24 * u),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  spacing: 8 * u,
                  runSpacing: 8 * u,
                  children: <Widget>[
                    if ((_category ?? '').isNotEmpty)
                      _pill(u, bg: _kTagBeige, fg: _kInk, label: _category!),
                    if (_shop?.verified ?? false)
                      _pill(
                        u,
                        bg: _kGreenBg,
                        fg: _kGreen,
                        label: 'Verified by NearZoop',
                        icon: Icons.verified_user_outlined,
                      ),
                    if (_shop?.onHoliday ?? false)
                      _pill(
                        u,
                        bg: const Color(0xFFFFE3E3),
                        fg: const Color(0xFFD92D20),
                        label: 'On holiday',
                      )
                    else if (_shop?.openNow == true)
                      _pill(u, bg: _kGreenBg, fg: _kGreen, label: 'Open now')
                    else if (_shop?.openNow == false)
                      _pill(
                        u,
                        bg: _kTagBeige,
                        fg: _kMuted,
                        label: 'Closed now',
                      ),
                  ],
                ),
                SizedBox(height: 14 * u),
                Text(
                  _shopName,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 32 * u,
                    letterSpacing: -0.5 * u,
                    color: _kInk,
                  ),
                ),
                if ((_shop?.address ?? '').isNotEmpty) ...<Widget>[
                  SizedBox(height: 4 * u),
                  Text(
                    _shop!.address!,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 14.5 * u,
                      color: _kMuted,
                    ),
                  ),
                ],
                SizedBox(height: 18 * u),
                _actionsRow(u),
                SizedBox(height: 24 * u),
                Text(
                  'Live offers · ${_liveOffers.length}',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 22 * u,
                    letterSpacing: -0.3 * u,
                    color: _kInk,
                  ),
                ),
                SizedBox(height: 12 * u),
                if (_liveOffers.isEmpty)
                  Text(
                    'No live offers from this business right now.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 14 * u,
                      color: _kMuted,
                    ),
                  )
                else
                  for (int i = 0; i < _liveOffers.length; i++) ...<Widget>[
                    if (i > 0) SizedBox(height: 12 * u),
                    HomeOfferCard(
                      u: u,
                      offer: _liveOffers[i],
                      saved: _savedIds.contains(_liveOffers[i].id),
                      selected: false,
                      onTap: () => _openOffer(_liveOffers[i]),
                      onToggleSave: () => _toggleSaved(_liveOffers[i]),
                    ),
                  ],
                SizedBox(height: 24 * u),
                Text(
                  'Details',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 22 * u,
                    letterSpacing: -0.3 * u,
                    color: _kInk,
                  ),
                ),
                SizedBox(height: 12 * u),
                _detailsCard(u),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero(double u, EdgeInsets insets) {
    final String? photo = _photo;
    return SizedBox(
      height: 200 * u,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: photo != null && photo.isNotEmpty
                ? CachedAppImage(
                    url: photo,
                    fit: BoxFit.cover,
                    errorWidget: const _StripesPainterWidget(),
                  )
                : const _StripesPainterWidget(),
          ),
          if (photo == null || photo.isEmpty)
            Positioned.fill(
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14 * u,
                    vertical: 6 * u,
                  ),
                  decoration: BoxDecoration(
                    color: _kWhite.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(999 * u),
                  ),
                  child: Text(
                    'shop front photo',
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontSize: 12 * u,
                      letterSpacing: 0.6 * u,
                      color: _kMuted,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14 * u,
            top: insets.top + 10 * u,
            child: _circleButton(
              u,
              icon: Icons.arrow_back_ios_new,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            right: 14 * u,
            top: insets.top + 10 * u,
            child: _circleButton(u, icon: Icons.upload_outlined, onTap: _share),
          ),
        ],
      ),
    );
  }

  Widget _circleButton(
    double u, {
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return TapFeedback.pill(
      onTap: onTap,
      child: Container(
        width: 48 * u,
        height: 48 * u,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _kWhite,
          shape: BoxShape.circle,
          border: Border.all(color: _kInk, width: 1.8 * u),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _kInk,
              offset: Offset(2.5 * u, 2.5 * u),
              blurRadius: 0,
            ),
          ],
        ),
        child: Icon(icon, size: 20 * u, color: _kInk),
      ),
    );
  }

  Widget _pill(
    double u, {
    required Color bg,
    required Color fg,
    required String label,
    IconData? icon,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12 * u, vertical: 7 * u),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999 * u),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 14 * u, color: fg),
            SizedBox(width: 5 * u),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: 13 * u,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionsRow(double u) {
    Widget action({
      required IconData icon,
      required String label,
      required String sub,
      required bool orange,
      required VoidCallback onTap,
    }) {
      final Color fg = orange ? _kWhite : _kInk;
      return Expanded(
        child: TapFeedback.sticker(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 16 * u),
            decoration: BoxDecoration(
              color: orange ? _kOrange : _kWhite,
              borderRadius: BorderRadius.circular(16 * u),
              border: Border.all(color: _kInk, width: 1.8 * u),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: _kInk,
                  offset: Offset(3 * u, 3 * u),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 22 * u, color: fg),
                SizedBox(height: 6 * u),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 15 * u,
                    color: fg,
                  ),
                ),
                SizedBox(height: 2 * u),
                Text(
                  sub,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w500,
                    fontSize: 12.5 * u,
                    color: orange ? _kWhite.withValues(alpha: 0.85) : _kMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        action(
          icon: Icons.navigation_outlined,
          label: 'Directions',
          sub: _distanceLabel,
          orange: true,
          onTap: _openDirections,
        ),
        SizedBox(width: 10 * u),
        action(
          icon: Icons.call_outlined,
          label: 'Call',
          sub: 'Shop',
          orange: false,
          onTap: _callShop,
        ),
        SizedBox(width: 10 * u),
        action(
          icon: _following ? Icons.check : Icons.add,
          label: _following ? 'Following' : 'Follow',
          sub: 'Updates',
          orange: false,
          onTap: _follow,
        ),
      ],
    );
  }

  Widget _detailsCard(double u) {
    final List<Widget> rows = <Widget>[];
    void addRow(Widget row) {
      if (rows.isNotEmpty) {
        rows.add(const Divider(height: 1, color: Color(0xFFE7DCC2)));
      }
      rows.add(row);
    }

    if ((_shop?.todayHoursLabel ?? '').isNotEmpty) {
      addRow(_detailRow(u, Icons.schedule, 'Today', _shop!.todayHoursLabel!));
    }
    if ((_shop?.phone ?? '').isNotEmpty) {
      addRow(
        _detailRow(
          u,
          Icons.call_outlined,
          _formatPhone(_shop!.phone!),
          'Listed by the shop',
        ),
      );
    }
    final String locationTitle = widget.locality.isNotEmpty
        ? widget.locality
        : ((_shop?.address ?? '').isNotEmpty ? _shop!.address! : _shopName);
    addRow(
      _detailRow(
        u,
        Icons.location_on_outlined,
        locationTitle,
        '$_distanceLabel from you',
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(18 * u),
        border: Border.all(color: _kInk, width: 2 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      child: Column(children: rows),
    );
  }

  Widget _detailRow(double u, IconData icon, String title, String subtitle) {
    return Padding(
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
            child: Icon(icon, size: 22 * u, color: _kInk),
          ),
          SizedBox(width: 14 * u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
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
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
        ],
      ),
    );
  }
}

/// Diagonal cream stripes (the design's shop-photo placeholder ground),
/// same treatment as the offer detail hero.
class _StripesPainterWidget extends StatelessWidget {
  const _StripesPainterWidget();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _StripesPainter());
  }
}

class _StripesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFBF3DE),
    );
    final Paint stripe = Paint()
      ..color = const Color(0xFFF3E7C8)
      ..strokeWidth = size.width * 0.035
      ..style = PaintingStyle.stroke;
    final double step = size.width * 0.07;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height * 0.6, 0),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
