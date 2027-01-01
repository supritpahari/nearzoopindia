import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'home_screen.dart';
import 'phone_auth_service.dart';
import 'shop_details_screen.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kYellow = Color(0xFFFFC631);
const Color _kClosedBg = Color(0xFFFBF0D9);
const Color _kClosedBorder = Color(0xFFE7DCC2);
const Color _kRed = Color(0xFFD92D20);

/// Followed shops (design): the user's `follows/{uid}/shops` list,
/// enriched live from the catalogue (distance + live-offer count).
/// Shops with no live offers and no catalogue presence read as
/// "Shop has closed on NearZoop" with a Remove action.
class FollowedShopsScreen extends StatefulWidget {
  const FollowedShopsScreen({
    super.key,
    required this.offers,
    this.locality = '',
    this.initialFollowing,
    this.dataService,
    this.phoneAuthService,
    this.signedInPhone,
    this.fix,
    this.savedIds = const <String>{},
    this.onToggleSave,
  });

  final List<HomeOffer> offers;
  final String locality;
  final List<FollowingShop>? initialFollowing;
  final NearZoopDataService? dataService;
  final PhoneAuthService? phoneAuthService;
  final String? signedInPhone;
  final dynamic fix;
  final Set<String> savedIds;
  final ValueChanged<HomeOffer>? onToggleSave;

  @override
  State<FollowedShopsScreen> createState() => _FollowedShopsScreenState();
}

class _FollowedShopsScreenState extends State<FollowedShopsScreen> {
  List<FollowingShop> _following = <FollowingShop>[];
  StreamSubscription<List<FollowingShop>>? _sub;
  bool _loaded = false;

  bool get _signedIn =>
      (widget.signedInPhone ?? '').isNotEmpty ||
      widget.initialFollowing != null;

  @override
  void initState() {
    super.initState();
    trackScreen('followed_shops');
    if (widget.initialFollowing != null) {
      _following = List<FollowingShop>.from(widget.initialFollowing!);
      _loaded = true;
      return;
    }
    NearZoopDataService? service = widget.dataService;
    if (service == null) {
      try {
        service = NearZoopDataService();
      } catch (_) {
        service = null;
      }
    }
    if (service == null || !_signedIn) {
      _loaded = true;
      return;
    }
    _sub = service.watchFollowing().listen(
      (List<FollowingShop> list) {
        if (!mounted) return;
        setState(() {
          _following = list;
          _loaded = true;
        });
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(() => _loaded = true);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  List<HomeOffer> _shopOffers(FollowingShop f) {
    return widget.offers
        .where(
          (HomeOffer o) =>
              (f.shopUid.isNotEmpty && o.shopUid == f.shopUid) ||
              o.shopName == f.shopName,
        )
        .toList();
  }

  Future<void> _unfollow(FollowingShop f) async {
    setState(() => _following.removeWhere((x) => x.shopUid == f.shopUid));
    final NearZoopDataService? service = widget.dataService;
    if (service == null) return;
    try {
      await service.unfollowShop(f.shopUid);
    } catch (_) {
      if (!mounted) return;
      _snack('Couldn’t unfollow. Try again.');
    }
  }

  Future<void> _openShop(FollowingShop f) async {
    final List<HomeOffer> shopOffers = _shopOffers(f);
    final List<HomeOffer> live = shopOffers
        .where((HomeOffer o) => !o.expired)
        .toList();
    final HomeOffer? seed = live.isNotEmpty
        ? live.first
        : (shopOffers.isNotEmpty ? shopOffers.first : null);
    if (seed == null || widget.fix == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ShopDetailsScreen(
          seedOffer: seed,
          offers: widget.offers,
          fix: widget.fix,
          locality: widget.locality,
          savedIds: widget.savedIds,
          onToggleSave: widget.onToggleSave,
          signedInPhone: widget.signedInPhone,
          dataService: widget.dataService,
          phoneAuthService: widget.phoneAuthService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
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
              SizedBox(width: 14 * u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Followed shops',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 26 * u,
                        letterSpacing: -0.5 * u,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 2 * u),
                    Text(
                      'We’ll tell you when they post, if notifications are on',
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
          SizedBox(height: 20 * u),
          if (!_signedIn)
            _empty(
              u,
              'Sign in to see followed shops.',
              'Follow a shop and its new offers will land in your inbox.',
            )
          else if (!_loaded)
            const SizedBox.shrink()
          else if (_following.isEmpty)
            _empty(
              u,
              'Not following any shops yet.',
              'Open a shop and tap Follow — we’ll tell you when it posts.',
            )
          else
            for (int i = 0; i < _following.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: 12 * u),
              _row(u, _following[i]),
            ],
        ],
      ),
    );
  }

  Widget _row(double u, FollowingShop f) {
    final List<HomeOffer> shopOffers = _shopOffers(f);
    final List<HomeOffer> live = shopOffers
        .where((HomeOffer o) => !o.expired)
        .toList();
    final bool closed = shopOffers.isEmpty;
    final double? nearest = live.isEmpty
        ? null
        : (live.map((HomeOffer o) => o.distanceKm).toList()..sort()).first;
    final String meta = closed
        ? 'Shop has closed on NearZoop'
        : [
            if (widget.locality.isNotEmpty) widget.locality,
            if (nearest != null)
              nearest < 1
                  ? '${(nearest * 1000).round()} m'
                  : '${nearest.toStringAsFixed(1)} km',
            '${live.length} live offer${live.length == 1 ? '' : 's'}',
          ].join(' · ');
    final String initial = f.shopName.isNotEmpty
        ? f.shopName[0].toUpperCase()
        : 'N';
    return TapFeedback.sticker(
      onTap: closed ? null : () => _openShop(f),
      child: Container(
        padding: EdgeInsets.all(14 * u),
        decoration: BoxDecoration(
          color: closed ? _kClosedBg : _kWhite,
          borderRadius: BorderRadius.circular(20 * u),
          border: Border.all(
            color: closed ? _kClosedBorder : _kInk,
            width: closed ? 1.6 * u : 2.2 * u,
          ),
          boxShadow: closed
              ? null
              : <BoxShadow>[
                  BoxShadow(
                    color: _kInk,
                    offset: Offset(3 * u, 3 * u),
                    blurRadius: 0,
                  ),
                ],
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 52 * u,
              height: 52 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: closed ? const Color(0xFFE4E0D2) : _kYellow,
                borderRadius: BorderRadius.circular(16 * u),
                border: Border.all(
                  color: closed ? _kClosedBorder : _kInk,
                  width: 1.8 * u,
                ),
              ),
              child: Text(
                initial,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 22 * u,
                  color: closed ? _kMuted : _kInk,
                ),
              ),
            ),
            SizedBox(width: 13 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    f.shopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 16.5 * u,
                      color: closed ? _kMuted : _kInk,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 13.5 * u,
                      height: 1.3,
                      color: closed ? _kRed : _kMuted,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 10 * u),
            TapFeedback.sticker(
              onTap: () => _unfollow(f),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 16 * u,
                  vertical: 11 * u,
                ),
                decoration: BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.circular(14 * u),
                  border: Border.all(
                    color: closed ? _kMuted : _kInk,
                    width: 1.8 * u,
                  ),
                ),
                child: Text(
                  closed ? 'Remove' : 'Following',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5 * u,
                    color: closed ? _kMuted : _kInk,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(double u, String title, String body) {
    return Padding(
      padding: EdgeInsets.only(top: 40 * u),
      child: Column(
        children: <Widget>[
          Icon(Icons.storefront_outlined, size: 44 * u, color: _kMuted),
          SizedBox(height: 14 * u),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 20 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          Text(
            body,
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
