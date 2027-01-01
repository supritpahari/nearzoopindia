import 'src/analytics.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'change_location_screen.dart';
import 'home_screen_copy.dart';
import 'location_selection_screen.dart';
import 'location_service.dart';
import 'data_service.dart';
import 'edit_profile_screen.dart';
import 'ending_soon_screen.dart';
import 'followed_shops_screen.dart';
import 'for_you_screen.dart';
import 'my_coupons_screen.dart';
import 'my_savings_screen.dart';
import 'notification_settings_screen.dart';
import 'notifications_screen.dart';
import 'redemption_history_screen.dart';
import 'settings_screen.dart';
import 'src/location_setup_store.dart';
import 'src/push_service.dart';
import 'trending_screen.dart';
import 'offer_detail_screen.dart';
import 'recently_viewed_screen.dart';
import 'shop_details_screen.dart';
import 'phone_auth_service.dart';
import 'search_screen.dart';
import 'sign_in_screen.dart';
import 'widgets/app_motion.dart';
import 'widgets/cached_app_image.dart';
import 'widgets/nearzoop_map.dart';
import 'widgets/tap_feedback.dart';

/// One offer shown on the home feed.
///
/// Mirrors the public feed mirror fields the customer screens read
/// (`title`, `shopName`, `shopCategory`, `discountLabel`, `tileColor`,
/// `lat`/`lng`, `endsAt`) — see `ref/nearzoopweb/src/business/feed.ts`.
/// The default list is the design's sample set; a real feed loader can be
/// injected through [HomeScreen.offers] / [HomeScreen.offerLoader].
class HomeOffer {
  const HomeOffer({
    required this.id,
    required this.title,
    required this.shopName,
    required this.category,
    required this.tileLabel,
    required this.tileSub,
    required this.tileColor,
    required this.tileForeground,
    required this.distanceKm,
    required this.endsLabel,
    required this.pinLabel,
    this.offsetKm = const Offset(0, 0),
    this.saved = false,
    this.discount = 0,
    this.expired = false,
    this.description,
    this.startsLabel,
    this.startsAtIso,
    this.endsFullLabel,
    this.endsAtIso,
    this.redeemKind,
    this.redeemCode,
    this.redeemCustom,
    this.shopUid = '',
    this.shopPhotoUrl,
    this.views = 0,
    this.saves = 0,
  });

  final String id;
  final String title;
  final String shopName;
  final String category;
  final String tileLabel;
  final String tileSub;
  final Color tileColor;
  final Color tileForeground;
  final double distanceKm;
  final String endsLabel;
  final String pinLabel;

  /// East/north offset in km from the user's fix — positions the map pill.
  final Offset offsetKm;
  final bool saved;
  final double discount;

  /// True once the offer's end time has passed. Expired offers are
  /// hidden from Nearby/Explore/map pills but stay visible in Saved
  /// under "No longer available" until the user removes them.
  final bool expired;

  /// Detail-screen fields from the feed mirror (null on sample data):
  /// long description, formatted start/end, raw endsAt ISO for claims.
  final String? description;
  final String? startsLabel;
  final String? startsAtIso;
  final String? endsFullLabel;
  final String? endsAtIso;

  /// 'screen' | 'code' | 'coupon' | 'custom' (null = coupon default).
  final String? redeemKind;
  final String? redeemCode;
  final String? redeemCustom;
  final String shopUid;
  final String? shopPhotoUrl;

  /// Lifetime view/save counts from the feed mirror (0 on samples
  /// unless set) — powers Trending's ranking and stats line.
  final int views;
  final int saves;

  HomeOffer copyWith({bool? saved, bool? expired}) => HomeOffer(
    id: id,
    title: title,
    shopName: shopName,
    category: category,
    tileLabel: tileLabel,
    tileSub: tileSub,
    tileColor: tileColor,
    tileForeground: tileForeground,
    distanceKm: distanceKm,
    endsLabel: endsLabel,
    pinLabel: pinLabel,
    offsetKm: offsetKm,
    saved: saved ?? this.saved,
    discount: discount,
    expired: expired ?? this.expired,
    description: description,
    startsLabel: startsLabel,
    startsAtIso: startsAtIso,
    endsFullLabel: endsFullLabel,
    endsAtIso: endsAtIso,
    redeemKind: redeemKind,
    redeemCode: redeemCode,
    redeemCustom: redeemCustom,
    shopUid: shopUid,
    shopPhotoUrl: shopPhotoUrl,
    views: views,
    saves: saves,
  );
}

const Color _kInk = Color(0xFF1B1A17);
const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kYellow = Color(0xFFFFC631);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kSkeleton = Color(0xFFEEE3CB);
const Color _kTagAmberBg = Color(0xFFFFE3B3);
const Color _kAmberText = Color(0xFFB96A00);

/// Sample offers from the design frame ("8 offers nearby").
const List<HomeOffer> kSampleOffers = <HomeOffer>[
  HomeOffer(
    id: 'sample-bogo',
    title: 'Buy 1 plate, get 1 free',
    shopName: 'Phuchka Phactory',
    category: 'Food',
    tileLabel: 'BOGO',
    tileSub: 'PLATES',
    tileColor: Color(0xFFFF4B2B),
    tileForeground: Color(0xFFFFFFFF),
    distanceKm: 0.35,
    endsLabel: 'Ends today · 9:00 PM',
    pinLabel: 'BOGO',
    views: 212,
    saves: 48,
    offsetKm: Offset(0.5, -1.25),
    discount: 50,
  ),
  HomeOffer(
    id: 'sample-rosogolla',
    title: '10 rosogolla for the price of 8',
    shopName: 'Nolen Gur Sweets',
    category: 'Mishti',
    tileLabel: '10',
    tileSub: 'FOR 8',
    tileColor: Color(0xFFFF7EB5),
    tileForeground: Color(0xFF1B1A17),
    distanceKm: 0.45,
    endsLabel: 'Ends 24 Oct',
    pinLabel: '10',
    views: 98,
    saves: 31,
    offsetKm: Offset(-0.1, 0.1),
    saved: true,
    discount: 20,
  ),
  HomeOffer(
    id: 'sample-puja',
    title: 'Puja collection — flat 20% off',
    shopName: 'Gariahat Saree Ghar',
    category: 'Fashion',
    tileLabel: '20%',
    tileSub: 'OFF',
    tileColor: Color(0xFFFFC631),
    tileForeground: Color(0xFF1B1A17),
    distanceKm: 0.6,
    endsLabel: 'Ends 25 Oct',
    pinLabel: '20%',
    views: 160,
    saves: 39,
    offsetKm: Offset(0.3, 0.55),
    saved: true,
    discount: 20,
  ),
  HomeOffer(
    id: 'sample-headphones',
    title: 'Bluetooth headphones at ₹699',
    shopName: 'Mobile Junction',
    category: 'Electronics',
    tileLabel: '₹699',
    tileSub: 'TODAY',
    tileColor: Color(0xFF7FC8F8),
    tileForeground: Color(0xFF1B1A17),
    distanceKm: 0.9,
    endsLabel: 'Ends today · 11:59 PM',
    pinLabel: '₹699',
    views: 74,
    saves: 22,
    offsetKm: Offset(1.0, 0.75),
    discount: 15,
  ),
  HomeOffer(
    id: 'sample-grocery',
    title: '15% off on weekly grocery basket',
    shopName: 'Fresh Daily Store',
    category: 'Groceries',
    tileLabel: '15%',
    tileSub: 'OFF',
    tileColor: Color(0xFF8FD694),
    tileForeground: Color(0xFF1B1A17),
    distanceKm: 1.1,
    endsLabel: 'Ends 26 Oct',
    pinLabel: '15%',
    views: 40,
    saves: 9,
    offsetKm: Offset(1.35, -0.85),
    discount: 15,
  ),
  HomeOffer(
    id: 'sample-biryani',
    title: 'Buy 1 biryani, get 1 free',
    shopName: 'Arsalan Bites',
    category: 'Food',
    tileLabel: 'BOGO',
    tileSub: 'BIRYANI',
    tileColor: Color(0xFFFF4B2B),
    tileForeground: Color(0xFFFFFFFF),
    distanceKm: 1.3,
    endsLabel: 'Ends 27 Oct',
    pinLabel: 'B1G1',
    views: 65,
    saves: 18,
    offsetKm: Offset(-0.85, -0.45),
    discount: 50,
  ),
  HomeOffer(
    id: 'sample-kurta',
    title: 'Kurtas from ₹499 onwards',
    shopName: 'Ethnic Thread',
    category: 'Fashion',
    tileLabel: '₹499',
    tileSub: 'KURTAS',
    tileColor: Color(0xFFFF7EB5),
    tileForeground: Color(0xFF1B1A17),
    distanceKm: 1.6,
    endsLabel: 'Ends 28 Oct',
    pinLabel: '₹499',
    views: 30,
    saves: 7,
    offsetKm: Offset(-0.75, 0.55),
  ),
  HomeOffer(
    id: 'sample-doi',
    title: 'Mishti doi — buy 2 get 1',
    shopName: 'Balaram Mullick',
    category: 'Mishti',
    tileLabel: '2+1',
    tileSub: 'DOI',
    tileColor: Color(0xFFFFC631),
    tileForeground: Color(0xFF1B1A17),
    distanceKm: 1.9,
    endsLabel: 'Ends 30 Oct',
    pinLabel: '2+1',
    views: 52,
    saves: 12,
    offsetKm: Offset(0.8, 0.15),
    discount: 33,
  ),
];

typedef HomeOfferLoader = Future<List<HomeOffer>> Function();

enum _HomeTab { nearby, explore, saved, you }

enum _SortMode { nearest, ending, discount }

/// Bottom-sheet snap states (drag the handle to move between them):
/// peek = full-screen map + selected-offer card (design 3),
/// half = default half-map + offer list (design 1),
/// full = list dominates, map behind it (design 2).
enum _SheetExtent { peek, half, full }

/// Customer home — "4 _ Home _map-first_".
///
/// The painted map is the canvas (fix + dashed radius + offer pills), the
/// location chip / search / bell float on top, category pills scroll under
/// them, and a cream sheet with the offer list drags up over the map.
/// Bottom tabs: Nearby / Explore / Saved / You.
///
/// NOTE: the phone frame + fake status bar in the design image are not
/// reproduced — the real system bar is transparent over the map.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.locality = 'Gariahat',
    this.radiusKm = 2,
    this.fix,
    this.offers,
    this.offerLoader,
    this.dataService,
    this.phoneAuthService,
    this.useRealMap = true,
    this.notificationCount = 3,
    this.onEditLocation,
    this.offlineOverride,
    this.chosenAreaOverride,
  });

  /// Locality label shown in the location chip (e.g. "Gariahat").
  final String locality;

  /// Search radius in km — chip label, dashed circle, Nearby filter.
  final double radiusKm;

  /// GPS fix. Null falls back to the design neighbourhood (Gariahat).
  final LatLng? fix;

  /// Offers to show. When null, offers stream live from Firestore
  /// (`feed/` mirror, see `data_service.dart`); sample data is only a
  /// fallback while the first snapshot loads or in tests.
  final List<HomeOffer>? offers;
  final HomeOfferLoader? offerLoader;

  /// Live data service. Null + no [offers]/[offerLoader] => Firestore.
  final NearZoopDataService? dataService;

  /// Phone-auth service for the sign-in flow. Null builds the Firebase
  /// implementation inside the sign-in screen. Injectable for tests.
  final PhoneAuthService? phoneAuthService;

  /// False renders the static design-map artwork (widget tests).
  final bool useRealMap;

  final int notificationCount;

  /// Test overrides for the offline-cached and chosen-area home
  /// states. Null probes connectivity / location permission live.
  final bool? offlineOverride;
  final bool? chosenAreaOverride;

  /// Re-run the Locate step. Defaults to opening [LocationSelectionScreen].
  final VoidCallback? onEditLocation;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const LatLng _fallbackFix = LatLng(22.5186, 88.3655);
  // The design rail starts at Food — "no filter" is the unselected
  // state ('All' sentinel in [_category]), not a chip.
  static const List<String> _categories = <String>[
    'Food',
    'Mishti',
    'Fashion',
    'Groceries',
    'Electronics',
    'Beauty',
    'Services',
  ];

  _HomeTab _tab = _HomeTab.nearby;
  late double _radiusKm;
  String _category = 'All';

  /// Bottom-sheet snap state. The home screen opens at [half]
  /// (design 1); dragging the handle down → [peek] (design 3),
  /// up → [full] (design 2). See [_onHandlePanEnd].
  _SheetExtent _extent = _SheetExtent.half;
  bool _dragging = false;
  double _dragDy = 0;
  bool _fixing = false;
  _SortMode _sort = _SortMode.nearest;

  late LatLng _fix;
  late String _locality;
  final Set<String> _savedIds = <String>{};
  List<HomeOffer> _offers = kSampleOffers;
  String? _selectedOfferId;
  NearZoopDataService? _data;
  StreamSubscription<List<HomeOffer>>? _feedSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _locationPollTimer;
  StreamSubscription<List<CouponRecord>>? _couponSub;
  StreamSubscription<List<FollowingShop>>? _followingSub;
  int _couponCount = 0;
  int _followingCount = 0;
  bool _offline = false;
  bool _locationOff = false;
  DateTime? _lastSeenAt;
  StreamSubscription<Set<String>>? _savedSub;
  StreamSubscription<String?>? _phoneSub;
  StreamSubscription<CustomerProfile?>? _profileSub;
  StreamSubscription<List<CustomerNotification>>? _notifSub;
  int _unreadCount = 0;
  String? _signedInPhone;
  CustomerProfile? _profile;
  bool _feedLive = false;
  bool _feedError = false;

  /// True until the first feed snapshot (or a loader/live failure):
  /// the sheet shows the skeleton loading design meanwhile.
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    trackScreen('home');
    track('app_open');
    _unreadCount = widget.notificationCount;
    _offline = widget.offlineOverride ?? false;
    _locationOff = widget.chosenAreaOverride ?? false;
    _fix = widget.fix ?? _fallbackFix;
    _locality = widget.locality;
    _radiusKm = widget.radiusKm;
    for (final HomeOffer o in kSampleOffers) {
      if (o.saved) _savedIds.add(o.id);
    }
    if (widget.offers != null) {
      _offers = widget.offers!;
    } else {
      // No injected offers: show the skeleton until real data lands
      // (or fails), instead of flashing sample offers.
      _offers = <HomeOffer>[];
      _loading = true;
      if (widget.offerLoader != null) {
        widget.offerLoader!()
            .then((List<HomeOffer> loaded) {
              if (!mounted) return;
              setState(() {
                _loading = false;
                if (loaded.isNotEmpty) _offers = loaded;
              });
            })
            .catchError((Object _) {
              if (!mounted) return;
              setState(() {
                _loading = false;
                _feedError = true;
              });
            });
      } else {
        _startLiveData();
      }
    }
    unawaited(_probeStates());
    _startLocationPolling();
  }

  /// Offline-cached and chosen-area probes: real connectivity +
  /// location permission when not overridden (tests). The
  /// connectivity subscription keeps the offline banner live.
  Future<void> _probeStates() async {
    if (widget.offlineOverride == null) {
      try {
        // Check first: without a platform implementation (tests)
        // this throws before any EventChannel subscription exists.
        final List<ConnectivityResult> initial = await Connectivity()
            .checkConnectivity();
        if (!mounted) return;
        setState(
          () => _offline =
              initial.isEmpty ||
              initial.every(
                (ConnectivityResult r) => r == ConnectivityResult.none,
              ),
        );
        _connectivitySub = Connectivity().onConnectivityChanged.listen((
          List<ConnectivityResult> results,
        ) {
          if (!mounted) return;
          final bool offline =
              results.isEmpty ||
              results.every(
                (ConnectivityResult r) => r == ConnectivityResult.none,
              );
          setState(() => _offline = offline);
          if (!offline) _lastSeenAt = DateTime.now();
        }, onError: (Object _) {});
      } catch (_) {}
    }
    if (widget.chosenAreaOverride == null) {
      try {
        final ph.PermissionStatus status = await ph.Permission.location.status;
        if (!mounted) return;
        setState(() => _locationOff = !(status.isGranted || status.isLimited));
      } catch (_) {}
    }
  }

  /// Live path: anonymous sign-in (so saves sync), then the feed stream.
  /// Falls back silently to the sample set when Firebase isn't available
  /// (widget tests, desktop dev) — never a blank sheet.
  Future<void> _startLiveData() async {
    final NearZoopDataService data;
    try {
      data = widget.dataService ?? NearZoopDataService();
    } catch (_) {
      // Firebase not available (widget tests, desktop dev) — fall back
      // to the sample set and skip the live subscriptions.
      if (mounted) {
        setState(() {
          _loading = false;
          _offers = kSampleOffers;
        });
      }
      return;
    }
    _data = data;
    try {
      await data.ensureSignedIn();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _offers = kSampleOffers;
        });
      }
      return;
    }
    if (!mounted) return;
    // Initial identity, then live updates (phone sign-in links the
    // anonymous uid, so saved offers carry over).
    _signedInPhone = data.signedInPhone;
    if (_signedInPhone != null) {
      unawaited(data.ensureUserType());
      unawaited(PushService.instance.registerForUser(data.uid));
    }
    _phoneSub = data.watchSignedInPhone().listen((String? phone) {
      if (!mounted) return;
      setState(() => _signedInPhone = phone);
      if (phone != null) {
        // New accounts (incl. anon→phone links) get userType:'user'.
        unawaited(data.ensureUserType());
        // Push delivery: register this device's FCM token.
        unawaited(PushService.instance.registerForUser(data.uid));
        _resubscribeSaved();
        _subscribeNotifications();
        _couponSub?.cancel();
        _couponSub = _data?.watchMyCoupons().listen((List<CouponRecord> list) {
          if (!mounted) return;
          setState(() => _couponCount = list.length);
        }, onError: (Object _) {});
        _followingSub?.cancel();
        _followingSub = _data?.watchFollowing().listen((
          List<FollowingShop> list,
        ) {
          if (!mounted) return;
          setState(() => _followingCount = list.length);
        }, onError: (Object _) {});
      }
    });
    _profileSub = data.watchProfile().listen((CustomerProfile? profile) {
      if (!mounted) return;
      setState(() => _profile = profile);
    });
    _subscribeNotifications();
    _couponSub?.cancel();
    _couponSub = data.watchMyCoupons().listen((List<CouponRecord> list) {
      if (!mounted) return;
      setState(() => _couponCount = list.length);
    }, onError: (Object _) {});
    _followingSub?.cancel();
    _followingSub = data.watchFollowing().listen((List<FollowingShop> list) {
      if (!mounted) return;
      setState(() => _followingCount = list.length);
    }, onError: (Object _) {});
    _savedSub = data.watchSaved().listen((Set<String> ids) {
      if (!mounted) return;
      setState(() {
        _savedIds
          ..clear()
          ..addAll(ids);
      });
    });
    _subscribeFeed();
  }

  /// Restarts the saved-offers listener after identity changes so it
  /// binds to the (possibly linked) uid.
  void _resubscribeSaved() {
    _savedSub?.cancel();
    final NearZoopDataService? data = _data;
    if (data == null) return;
    _savedSub = data.watchSaved().listen((Set<String> ids) {
      if (!mounted) return;
      setState(() {
        _savedIds
          ..clear()
          ..addAll(ids);
      });
    });
  }

  /// Live unread count for the bell badge; the inbox stream re-emits
  /// when items are marked read, so the badge clears itself.
  void _subscribeNotifications() {
    _notifSub?.cancel();
    final NearZoopDataService? data = _data;
    if (data == null) return;
    _notifSub = data.watchCustomerNotifications().listen((
      List<CustomerNotification> items,
    ) {
      if (!mounted) return;
      setState(() {
        _unreadCount = items.where((CustomerNotification n) => !n.read).length;
      });
    }, onError: (Object _) {});
  }

  void _subscribeFeed() {
    _feedSub?.cancel();
    _feedSub = _data
        ?.watchFeed(fixLat: _fix.latitude, fixLng: _fix.longitude)
        .listen(
          (List<HomeOffer> offers) {
            if (!mounted) return;
            setState(() {
              _offers = offers;
              _loading = false;
              _feedLive = true;
              _feedError = false;
            });
          },
          onError: (Object _) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _feedError = true;
            });
          },
        );
  }

  @override
  void dispose() {
    _feedSub?.cancel();
    _savedSub?.cancel();
    _phoneSub?.cancel();
    _profileSub?.cancel();
    _notifSub?.cancel();
    _connectivitySub?.cancel();
    _locationPollTimer?.cancel();
    _couponSub?.cancel();
    _followingSub?.cancel();
    _data?.dispose();
    super.dispose();
  }

  String get _radiusLabel {
    final double km = _radiusKm;
    final String v = km % 1 == 0
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1);
    return '$v km';
  }

  bool _matches(HomeOffer o) => _category == 'All' || o.category == _category;

  /// The design's fixed rail, extended with any category the live feed
  /// actually carries (most-common first after the defaults).
  List<String> get _categoryOptions {
    final List<String> cats = List<String>.from(_categories);
    final Map<String, int> counts = <String, int>{};
    for (final HomeOffer o in _offers) {
      if (!o.expired) counts[o.category] = (counts[o.category] ?? 0) + 1;
    }
    final List<MapEntry<String, int>> extra =
        counts.entries
            .where((MapEntry<String, int> e) => !cats.contains(e.key))
            .toList()
          ..sort((a, b) {
            final int byCount = b.value.compareTo(a.value);
            return byCount != 0 ? byCount : a.key.compareTo(b.key);
          });
    cats.addAll(extra.map((MapEntry<String, int> e) => e.key));
    return cats;
  }

  List<HomeOffer> get _visibleOffers {
    // Expired offers only surface in the Saved tab's ended section.
    Iterable<HomeOffer> list = _offers
        .where((HomeOffer o) => _tab == _HomeTab.saved ? true : !o.expired)
        .where(_matches);
    if (_tab == _HomeTab.nearby) {
      list = list.where((HomeOffer o) => o.distanceKm <= _radiusKm);
    } else if (_tab == _HomeTab.saved) {
      list = list.where((HomeOffer o) => _savedIds.contains(o.id));
    }
    final List<HomeOffer> sorted = list.toList();
    switch (_sort) {
      case _SortMode.nearest:
        sorted.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      case _SortMode.ending:
        sorted.sort(
          (a, b) => _endsKey(a.endsLabel).compareTo(_endsKey(b.endsLabel)),
        );
      case _SortMode.discount:
        sorted.sort((a, b) => b.discount.compareTo(a.discount));
    }
    return sorted;
  }

  int _endsKey(String label) {
    final RegExpMatch? m = RegExp(
      r'(\d{1,2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)',
    ).firstMatch(label);
    if (m == null) return 1 << 30;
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
    final int month = months.indexOf(m.group(2)!) + 1;
    final int day = int.parse(m.group(1)!);
    return month * 100 + day;
  }

  void _toggleSaved(HomeOffer offer) {
    final bool nowSaved = !_savedIds.contains(offer.id);
    setState(() {
      if (nowSaved) {
        _savedIds.add(offer.id);
      } else {
        _savedIds.remove(offer.id);
      }
    });
    _data?.setSaved(offer.id, nowSaved);
  }

  /// Opens the offer detail design (hero, shop, dates, redeem card,
  /// Claim/Directions bar). Selection state updates on return so the
  /// map pill stays lit, matching the search-return flow.
  Future<void> _openOffer(HomeOffer offer) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OfferDetailScreen(
          offer: offer,
          fix: _fix,
          signedInPhone: _signedInPhone,
          saved: _savedIds.contains(offer.id),
          onToggleSave: () => _toggleSaved(offer),
          dataService: _data,
          phoneAuthService: widget.phoneAuthService,
          onOpenShop: () => _openShop(offer),
          allOffers: _offers,
          onSeeActiveOffers: () {
            Navigator.of(context).pop();
            setState(() {
              _tab = _HomeTab.nearby;
              _extent = _SheetExtent.full;
            });
          },
          onOpenOffer: _openOffer,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _selectedOfferId = offer.id);
  }

  /// Recently viewed (design 17): on-device history of opened offers
  /// and shops, grouped by day. Pushes the full-screen history page.
  Future<void> _openRecentlyViewed() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RecentlyViewedScreen(
          offers: _offers,
          fix: _fix,
          locality: _locality,
          savedIds: _savedIds,
          onToggleSave: _toggleSaved,
          signedInPhone: _signedInPhone,
          dataService: _data,
          phoneAuthService: widget.phoneAuthService,
        ),
      ),
    );
  }

  /// Notification inbox: live `customerNotifications` items,
  /// mark-all-read, tap-through to the offer.
  Future<void> _openNotifications() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          offers: _offers,
          fix: _fix,
          locality: _locality,
          savedIds: _savedIds,
          onToggleSave: _toggleSaved,
          onOpenOffer: _openOffer,
          signedInPhone: _signedInPhone,
          dataService: _data,
          phoneAuthService: widget.phoneAuthService,
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          locality: _locality,
          radiusKm: _radiusKm,
          signedInPhone: _signedInPhone,
          dataService: _data,
          phoneAuthService: widget.phoneAuthService,
          onOpenLocation: _editLocation,
          onRadiusChanged: (double km) {
            setState(() {
              _radiusKm = km;
              _selectedOfferId = null;
            });
            _subscribeFeed();
            unawaited(
              saveLocationSetup(locality: _locality, radiusKm: km, fix: _fix),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openMyCoupons() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MyCouponsScreen(
          offers: _offers,
          signedInPhone: _signedInPhone,
          dataService: _data,
          phoneAuthService: widget.phoneAuthService,
        ),
      ),
    );
  }

  Future<void> _openRedemptions() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RedemptionHistoryScreen(
          signedInPhone: _signedInPhone,
          dataService: _data,
        ),
      ),
    );
  }

  Future<void> _openSavings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            MySavingsScreen(signedInPhone: _signedInPhone, dataService: _data),
      ),
    );
  }

  Future<void> _openFollowedShops() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FollowedShopsScreen(
          offers: _offers,
          locality: _locality,
          fix: _fix,
          savedIds: _savedIds,
          onToggleSave: _toggleSaved,
          signedInPhone: _signedInPhone,
          dataService: _data,
          phoneAuthService: widget.phoneAuthService,
        ),
      ),
    );
  }

  Future<void> _openForYou() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ForYouScreen(
          offers: _offers,
          savedIds: _savedIds,
          radiusKm: _radiusKm,
          onToggleSave: _toggleSaved,
          onOpenOffer: _openOffer,
        ),
      ),
    );
  }

  Future<void> _openTrending() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TrendingScreen(
          offers: _offers,
          savedIds: _savedIds,
          radiusKm: _radiusKm,
          locality: _locality,
          onToggleSave: _toggleSaved,
          onOpenOffer: _openOffer,
        ),
      ),
    );
  }

  Future<void> _openEndingSoon() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            EndingSoonScreen(offers: _offers, onOpenOffer: _openOffer),
      ),
    );
  }

  /// Notification settings (design): master/category toggles +
  /// quiet hours, persisted to the user profile.
  Future<void> _openNotificationSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NotificationSettingsScreen(dataService: _data),
      ),
    );
  }

  /// Business details for an offer's shop (design 8): hero, status
  /// pills, Directions/Call/Follow, live offers, details card.
  Future<void> _openShop(HomeOffer offer) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ShopDetailsScreen(
          seedOffer: offer,
          offers: _offers,
          fix: _fix,
          locality: _locality,
          savedIds: _savedIds,
          onToggleSave: _toggleSaved,
          signedInPhone: _signedInPhone,
          dataService: _data,
          phoneAuthService: widget.phoneAuthService,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _selectedOfferId = offer.id);
  }

  Future<void> _openSearch() async {
    final String? pickedId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => SearchScreen(
          locality: _locality,
          radiusKm: _radiusKm,
          offers: _offers.where((HomeOffer o) => !o.expired).toList(),
          savedIds: _savedIds,
          onToggleSave: _toggleSaved,
        ),
      ),
    );
    if (!mounted || pickedId == null) return;
    setState(() {
      _selectedOfferId = pickedId;
      _tab = _HomeTab.nearby;
      _extent = _SheetExtent.full;
    });
  }

  Future<void> _editLocation() async {
    if (widget.onEditLocation != null) {
      widget.onEditLocation!();
      return;
    }
    final ChangeLocationResult? changed = await Navigator.of(context)
        .push<ChangeLocationResult>(
          MaterialPageRoute<ChangeLocationResult>(
            builder: (_) => ChangeLocationScreen(
              initialFix: _fix,
              initialLocality: _locality,
              initialRadiusKm: _radiusKm,
              useRealMap: widget.useRealMap,
            ),
          ),
        );
    if (changed == null || !mounted) return;
    setState(() {
      _fix = changed.fix;
      _locality = changed.place;
      _radiusKm = changed.radiusKm;
      _selectedOfferId = null;
    });
    _subscribeFeed();
  }

  /// Periodic location refresh (every 30 s while Home is active),
  /// keeping the map fix, locality, distances and feed in sync with
  /// the device's real position. Only re-subscribes the feed when
  /// the fix actually changed, and stays silent on errors so a
  /// transient GPS failure never interrupts the user.
  void _startLocationPolling() {
    _locationPollTimer?.cancel();
    _locationPollTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_refreshLocationQuietly()),
    );
  }

  Future<void> _refreshLocationQuietly() async {
    if (_fixing || !mounted) return;
    if (_locationOff || widget.chosenAreaOverride == true) return;
    try {
      final LocationResult result = await resolveCurrentLocation();
      if (!mounted || result.status != LocationStatus.found) return;
      final double? lat = result.lat;
      final double? lng = result.lng;
      final String place = (result.place ?? '').trim();
      final bool moved =
          lat != null && lng != null && (_fix.latitude - lat).abs() > 0.00001 ||
          (lng != null && (_fix.longitude - lng).abs() > 0.00001);
      if (!moved && (place.isEmpty || place == _locality)) return;
      setState(() {
        if (lat != null && lng != null) _fix = LatLng(lat, lng);
        if (place.isNotEmpty) _locality = place;
      });
      if (moved) _subscribeFeed();
    } catch (_) {}
  }

  Future<void> _refix() async {
    if (_fixing) return;
    setState(() => _fixing = true);
    final LocationResult result = await resolveCurrentLocation();
    if (!mounted) return;
    setState(() => _fixing = false);
    if (result.status == LocationStatus.found) {
      setState(() {
        if (result.lat != null && result.lng != null) {
          _fix = LatLng(result.lat!, result.lng!);
          _subscribeFeed();
        }
        final String place = (result.place ?? '').trim();
        if (place.isNotEmpty) _locality = place;
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t get a fix right now.')),
      );
    }
  }

  /// Handle drag: follow the finger live, then snap to the nearest of
  /// the three extents on release — a fling moves exactly one step in
  /// the fling direction (down: full→half→peek, up: peek→half→full).
  void _onHandlePanStart(DragStartDetails _) {
    setState(() => _dragging = true);
  }

  void _onHandlePanUpdate(DragUpdateDetails details) {
    setState(() => _dragDy += details.delta.dy);
  }

  static _SheetExtent _stepDown(_SheetExtent e) => switch (e) {
    _SheetExtent.full => _SheetExtent.half,
    _SheetExtent.half => _SheetExtent.peek,
    _SheetExtent.peek => _SheetExtent.peek,
  };

  static _SheetExtent _stepUp(_SheetExtent e) => switch (e) {
    _SheetExtent.peek => _SheetExtent.half,
    _SheetExtent.half => _SheetExtent.full,
    _SheetExtent.full => _SheetExtent.full,
  };

  void _onHandlePanEnd(
    DragEndDetails details,
    double peekTop,
    double halfTop,
    double fullTop,
  ) {
    final double velocity = details.velocity.pixelsPerSecond.dy;
    final double startTop = switch (_extent) {
      _SheetExtent.peek => peekTop,
      _SheetExtent.half => halfTop,
      _SheetExtent.full => fullTop,
    };
    final double currentTop = startTop + _dragDy;
    setState(() {
      if (velocity > 250) {
        _extent = _stepDown(_extent);
      } else if (velocity < -250) {
        _extent = _stepUp(_extent);
      } else {
        // Nearest snap point wins.
        final Map<_SheetExtent, double> snaps = <_SheetExtent, double>{
          _SheetExtent.peek: peekTop,
          _SheetExtent.half: halfTop,
          _SheetExtent.full: fullTop,
        };
        _extent = snaps.entries
            .reduce(
              (a, b) =>
                  (a.value - currentTop).abs() <= (b.value - currentTop).abs()
                  ? a
                  : b,
            )
            .key;
      }
      _dragging = false;
      _dragDy = 0;
    });
  }

  Future<void> _openDirections(HomeOffer offer) async {
    // Destination = the fix + the offer's east/north offset.
    final double lat = _fix.latitude + offer.offsetKm.dy / 111.32;
    final double lng =
        _fix.longitude +
        offer.offsetKm.dx /
            (111.32 * math.max(math.cos(_fix.latitude * math.pi / 180), 0.01));
    final Uri url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );
    final bool ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Directions are unavailable right now.')),
      );
    }
  }

  void _openSortSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kCream,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final _SortMode mode in _SortMode.values)
                ListTile(
                  leading: Icon(
                    mode == _sort ? Icons.check : Icons.sort,
                    color: _kInk,
                  ),
                  title: Text(
                    switch (mode) {
                      _SortMode.nearest => kSortLabels[0],
                      _SortMode.ending => kSortLabels[1],
                      _SortMode.discount => kSortLabels[2],
                    },
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                  onTap: () {
                    setState(() => _sort = mode);
                    Navigator.pop(sheetContext);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.sizeOf(context);
    final double topInset = MediaQuery.paddingOf(context).top;
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    final double u = size.width / 396;
    final double mapHeight = size.height * 0.47;
    final double tabBarHeight = 64 * u + bottomInset;
    // Bottom-sheet snap tops: half = default (map + list, design 1),
    // full = list dominates (design 2), peek = card over full map
    // (design 3). The map area animates between the same extents.
    final double halfTop = mapHeight - 26 * u;
    final double fullTop = size.height * 0.14;
    final double peekTop = size.height - 235 * u;
    final double currentMapHeight = switch (_extent) {
      _SheetExtent.peek => size.height,
      _SheetExtent.half => mapHeight,
      _SheetExtent.full => fullTop + 26 * u,
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: _kWhite,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: _kCream,
        body: Stack(
          children: <Widget>[
            // ---- Map canvas (height follows the sheet extent) ----
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              left: 0,
              right: 0,
              top: 0,
              height: currentMapHeight,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: <Widget>[
                  Positioned.fill(
                    child: widget.useRealMap
                        ? NearZoopMap(
                            fix: _fix,
                            radiusKm: _radiusKm,
                            pins: <NearZoopMapPin>[
                              for (final HomeOffer o in _offers.where(
                                (HomeOffer o) => !o.expired,
                              ))
                                NearZoopMapPin(
                                  id: o.id,
                                  position: _offerLatLng(o),
                                  label: o.pinLabel,
                                  color: o.tileColor,
                                  foreground: o.tileForeground,
                                  selected: o.id == _selectedOfferId,
                                  onTap: () =>
                                      setState(() => _selectedOfferId = o.id),
                                ),
                            ],
                          )
                        : Stack(
                            children: <Widget>[
                              Positioned.fill(
                                child: Image.asset(
                                  'assets/images/location_map.png',
                                  fit: BoxFit.cover,
                                  isAntiAlias: true,
                                  filterQuality: FilterQuality.high,
                                ),
                              ),
                              // Static design-mock radius: dashed red
                              // circle + blue dot at its centre (the real
                              // map draws these as GeoJSON layers).
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _HomeDashedCirclePainter(
                                    center: Offset(
                                      MediaQuery.sizeOf(context).width * 0.513,
                                      currentMapHeight * 0.87,
                                    ),
                                    rx:
                                        MediaQuery.sizeOf(context).width *
                                        0.425,
                                    ry: currentMapHeight * 0.32,
                                  ),
                                ),
                              ),
                              Positioned(
                                left:
                                    MediaQuery.sizeOf(context).width * 0.513 -
                                    11 * u,
                                top: currentMapHeight * 0.87 - 11 * u,
                                child: Container(
                                  width: 22 * u,
                                  height: 22 * u,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2B7BF2),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _kWhite,
                                      width: 3 * u,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  // Offer price pills (static mock only — the real map
                  // renders them as geographic markers via NearZoopMap,
                  // so they stay glued to their shops when panning).
                  if (!widget.useRealMap)
                    for (final HomeOffer o in _offers.where(
                      (HomeOffer o) => !o.expired,
                    ))
                      _MapPill(
                        label: o.pinLabel,
                        position: _pillPosition(o, u, currentMapHeight),
                        selected: o.id == _selectedOfferId,
                        onTap: () => setState(() => _selectedOfferId = o.id),
                      ),
                  // Re-fix button (hidden in full: the sheet's own
                  // search/map rounds replace the map chrome there).
                  if (_extent != _SheetExtent.full)
                    Positioned(
                      right: 14 * u,
                      top: _extent == _SheetExtent.peek
                          ? peekTop - 124 * u
                          : currentMapHeight * 0.62,
                      child: _RoundMapButton(
                        u: u,
                        icon: Icons.my_location,
                        onTap: _refix,
                      ),
                    ),
                  if (_extent == _SheetExtent.peek)
                    Positioned(
                      right: 14 * u,
                      top: peekTop - 64 * u,
                      child: TapFeedback.sticker(
                        onTap: () =>
                            setState(() => _extent = _SheetExtent.half),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14 * u,
                            vertical: 9 * u,
                          ),
                          decoration: BoxDecoration(
                            color: _kWhite,
                            borderRadius: BorderRadius.circular(14 * u),
                            border: Border.all(color: _kInk, width: 1.8 * u),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: _kInk,
                                offset: Offset(2 * u, 2 * u),
                                blurRadius: 0,
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(Icons.list, size: 18 * u, color: _kInk),
                              SizedBox(width: 6 * u),
                              Text(
                                'List',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14 * u,
                                  color: _kInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      right: 14 * u,
                      top: currentMapHeight * 0.62 + 54 * u,
                      child: _RoundMapButton(
                        u: u,
                        icon: Icons.map_outlined,
                        onTap: () => setState(
                          () => _extent = _extent == _SheetExtent.full
                              ? _SheetExtent.half
                              : _SheetExtent.peek,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ---- Top chrome per extent ----
            // full: search/map rounds. half: location chip + search +
            // bell. peek: back button + "locality · radius · N offers".
            Positioned(
              left: 14 * u,
              right: 14 * u,
              top: topInset + 10 * u,
              child: _extent == _SheetExtent.full
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        _RoundMapButton(
                          u: u,
                          icon: Icons.search,
                          onTap: _openSearch,
                        ),
                        SizedBox(width: 10 * u),
                        _RoundMapButton(
                          u: u,
                          icon: Icons.map_outlined,
                          onTap: () =>
                              setState(() => _extent = _SheetExtent.half),
                        ),
                      ],
                    )
                  : _extent == _SheetExtent.half
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: _StickerBox(
                            u: u,
                            onTap: _editLocation,
                            // Fixed 48u height — exactly matching the
                            // search/bell square buttons beside it (the
                            // design's top row is one uniform height).
                            child: SizedBox(
                              height: 48 * u,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 14 * u,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.my_location,
                                      size: 22 * u,
                                      color: _kOrange,
                                    ),
                                    SizedBox(width: 10 * u),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          Text(
                                            _locationOff
                                                ? 'CHOSEN AREA'
                                                : 'YOUR LOCATION',
                                            style: TextStyle(
                                              fontFamily: 'IBMPlexMono',
                                              fontWeight: FontWeight.w500,
                                              fontSize: 11 * u,
                                              letterSpacing: 1.6 * u,
                                              color: _kMuted,
                                            ),
                                          ),
                                          SizedBox(height: 2 * u),
                                          Row(
                                            children: <Widget>[
                                              Flexible(
                                                child: Text(
                                                  _locality,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: 'Inter',
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 17 * u,
                                                    color: _kInk,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                ' · $_radiusLabel',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 17 * u,
                                                  color: _kMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.keyboard_arrow_down,
                                      size: 22 * u,
                                      color: _kInk,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 10 * u),
                        _SquareButton(
                          u: u,
                          icon: Icons.search,
                          onTap: _openSearch,
                        ),
                        SizedBox(width: 10 * u),
                        _SquareButton(
                          u: u,
                          icon: Icons.notifications_none,
                          badge: _unreadCount,
                          onTap: _openNotifications,
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        _RoundMapButton(
                          u: u,
                          icon: Icons.arrow_back_ios_new,
                          // Back: return to the default home screen
                          // (Nearby tab, half-raised sheet). The
                          // location pill beside it opens Change
                          // Location instead.
                          onTap: () => setState(() {
                            _tab = _HomeTab.nearby;
                            _extent = _SheetExtent.half;
                          }),
                        ),
                        SizedBox(width: 10 * u),
                        Expanded(
                          child: _StickerBox(
                            u: u,
                            onTap: _editLocation,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14 * u,
                                vertical: 12 * u,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    Icons.place_outlined,
                                    size: 20 * u,
                                    color: _kOrange,
                                  ),
                                  SizedBox(width: 8 * u),
                                  Flexible(
                                    child: Text(
                                      '$_locality · $_radiusLabel · ${_visibleOffers.length} offers',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16 * u,
                                        color: _kInk,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),

            // ---- Category pills on the map (half + peek) ----
            if (_extent != _SheetExtent.full)
              Positioned(
                left: 0,
                right: 0,
                top: topInset + 82 * u,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: 14 * u),
                  child: Row(
                    children: <Widget>[
                      // Filters lead pill (peek/design 3 only): opens
                      // the sort sheet.
                      if (_extent == _SheetExtent.peek) ...<Widget>[
                        _CategoryChip(
                          u: u,
                          label: _activeFilterCount > 0
                              ? 'Filters · $_activeFilterCount'
                              : 'Filters',
                          selected: _activeFilterCount > 0,
                          onTap: _openSortSheet,
                        ),
                        SizedBox(width: 8 * u),
                      ],
                      for (final String c in _categoryOptions) ...<Widget>[
                        _CategoryChip(
                          u: u,
                          label: c,
                          selected: _category == c,
                          // Tapping the active chip clears the filter.
                          onTap: () => setState(
                            () => _category = _category == c ? 'All' : c,
                          ),
                        ),
                        SizedBox(width: 8 * u),
                      ],
                    ],
                  ),
                ),
              ),

            // ---- Bottom sheet: peek <-> half <-> full ----
            Builder(
              builder: (BuildContext context) {
                final double startTop = switch (_extent) {
                  _SheetExtent.peek => peekTop,
                  _SheetExtent.half => halfTop,
                  _SheetExtent.full => fullTop,
                };
                final double sheetTop = (startTop + _dragDy).clamp(
                  fullTop,
                  peekTop,
                );
                final bool isPeek = _extent == _SheetExtent.peek;
                final Widget sheet = Container(
                  decoration: BoxDecoration(
                    // Peek is a floating card over the full-screen map:
                    // no cream sheet background, no border.
                    color: isPeek ? Colors.transparent : _kCream,
                    border: isPeek
                        ? Border.all(color: Colors.transparent, width: 0)
                        : Border.all(color: _kInk, width: 2 * u),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(26 * u),
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      _sheetHandle(u, peekTop, halfTop, fullTop),
                      if (!isPeek)
                        // Tab switches swap instantly; the incoming list's
                        // staggered card entrance is the transition (an
                        // AnimatedSwitcher cross-fade here ghosted against
                        // the stagger and looked rough).
                        Expanded(child: _sheetBody(u))
                      else
                        _peekBody(u),
                    ],
                  ),
                );
                if (_dragging) {
                  // Follow the finger 1:1 while dragging (no tween lag).
                  return Positioned(
                    left: 0,
                    right: 0,
                    top: sheetTop,
                    bottom: isPeek ? 0 : tabBarHeight,
                    child: sheet,
                  );
                }
                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  left: 0,
                  right: 0,
                  top: sheetTop,
                  bottom: isPeek ? 0 : tabBarHeight,
                  child: sheet,
                );
              },
            ),

            // ---- Bottom tab bar (half + full; hidden in peek) ----
            if (_extent != _SheetExtent.peek)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: tabBarHeight,
                child: Container(
                  decoration: BoxDecoration(
                    color: _kWhite,
                    border: Border(
                      top: BorderSide(color: _kInk, width: 2 * u),
                    ),
                  ),
                  padding: EdgeInsets.only(bottom: bottomInset),
                  child: LayoutBuilder(
                    builder:
                        (BuildContext context, BoxConstraints constraints) {
                          final double slotW =
                              constraints.maxWidth / _HomeTab.values.length;
                          return Stack(
                            children: <Widget>[
                              // Sliding selection pill: one pill that
                              // travels to the active tab instead of a
                              // per-tab pill popping in/out.
                              AnimatedPositioned(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                left: slotW * _tab.index + (slotW - 58 * u) / 2,
                                top: 8 * u,
                                width: 58 * u,
                                height: 30 * u,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _kYellow,
                                    borderRadius: BorderRadius.circular(18 * u),
                                    border: Border.all(
                                      color: _kInk,
                                      width: 1.6 * u,
                                    ),
                                  ),
                                ),
                              ),
                              Row(
                                children: <Widget>[
                                  _tabItem(
                                    u,
                                    _HomeTab.nearby,
                                    Icons.location_on,
                                    'Nearby',
                                  ),
                                  _tabItem(
                                    u,
                                    _HomeTab.explore,
                                    Icons.grid_view,
                                    'Explore',
                                  ),
                                  _tabItem(
                                    u,
                                    _HomeTab.saved,
                                    Icons.bookmark_border,
                                    'Saved',
                                  ),
                                  _tabItem(
                                    u,
                                    _HomeTab.you,
                                    Icons.person_outline,
                                    'You',
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Shop location from the offer's east/north offset from the fix —
  /// the geographic anchor for its map pill/marker.
  LatLng _offerLatLng(HomeOffer o) {
    final double lat = _fix.latitude + o.offsetKm.dy / 111.32;
    final double lng =
        _fix.longitude +
        o.offsetKm.dx /
            (111.32 * math.max(math.cos(_fix.latitude * math.pi / 180), 0.01));
    return LatLng(lat, lng);
  }

  Offset _pillPosition(HomeOffer o, double u, double mapHeight) {
    final Size size = MediaQuery.sizeOf(context);
    final double centerX = size.width / 2;
    final double centerY = mapHeight * 0.56;
    // Matches NearZoopMap's fit-to-circle framing: the radius spans
    // ~92% of the map width, so pills sit at their true offsets.
    final double pxPerKm = (size.width * 0.92) / (2 * _radiusKm);
    final double x = centerX + o.offsetKm.dx * pxPerKm;
    final double y = centerY - o.offsetKm.dy * pxPerKm;
    // In the full extent the visible map is a sliver, so the lower
    // clamp bound must not exceed the upper one.
    final double minY = math.min(120 * u, mapHeight);
    final double maxY = math.max(minY, mapHeight - 30 * u);
    return Offset(x.clamp(36 * u, size.width - 36 * u), y.clamp(minY, maxY));
  }

  /// Drag handle: drag down → peek, up → full; a plain tap steps up
  /// one extent (peek → half → full → half).
  Widget _sheetHandle(
    double u,
    double peekTop,
    double halfTop,
    double fullTop,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: _onHandlePanStart,
      onPanUpdate: _onHandlePanUpdate,
      onPanEnd: (DragEndDetails d) =>
          _onHandlePanEnd(d, peekTop, halfTop, fullTop),
      onTap: () => setState(
        () => _extent = switch (_extent) {
          _SheetExtent.peek => _SheetExtent.half,
          _SheetExtent.half => _SheetExtent.full,
          _SheetExtent.full => _SheetExtent.half,
        },
      ),
      child: Padding(
        padding: EdgeInsets.only(top: 10 * u, bottom: 8 * u),
        child: Container(
          width: 44 * u,
          height: 5 * u,
          decoration: BoxDecoration(
            color: _kInk,
            borderRadius: BorderRadius.circular(3 * u),
          ),
        ),
      ),
    );
  }

  /// Peek body (design 1): the selected offer as a compact card over the
  /// map, with the Directions CTA below it.
  Widget _peekBody(double u) {
    final HomeOffer? selected = _selectedOffer();
    return Padding(
      padding: EdgeInsets.fromLTRB(16 * u, 4 * u, 16 * u, 16 * u),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (selected != null)
            Container(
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
              padding: EdgeInsets.all(12 * u),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 64 * u,
                    height: 64 * u,
                    decoration: BoxDecoration(
                      color: selected.tileColor,
                      borderRadius: BorderRadius.circular(12 * u),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          selected.tileLabel,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w900,
                            fontSize: 20 * u,
                            color: selected.tileForeground,
                          ),
                        ),
                        Text(
                          selected.tileSub,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                            fontSize: 9 * u,
                            letterSpacing: 0.8 * u,
                            color: selected.tileForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 12 * u),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          selected.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 16 * u,
                            height: 1.15,
                            color: _kInk,
                          ),
                        ),
                        SizedBox(height: 3 * u),
                        Text(
                          '${selected.shopName} · ${selected.distanceKm < 1 ? '${(selected.distanceKm * 1000).round()} m' : '${selected.distanceKm.toStringAsFixed(1)} km'} · ${selected.endsLabel}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w500,
                            fontSize: 12.5 * u,
                            height: 1.3,
                            color: _kMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TapFeedback.pill(
                    onTap: () => _toggleSaved(selected),
                    child: Container(
                      width: 38 * u,
                      height: 38 * u,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _savedIds.contains(selected.id)
                            ? _kTagAmberBg
                            : Colors.transparent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _savedIds.contains(selected.id)
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        size: 20 * u,
                        color: _savedIds.contains(selected.id)
                            ? _kOrange
                            : _kMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (selected != null) ...<Widget>[
            SizedBox(height: 12 * u),
            SignInCta(
              label: 'Directions · Google Maps',
              onTap: () => _openDirections(selected),
              icon: Icons.navigation_outlined,
              width: double.infinity,
              height: 52 * u,
              fontSize: 16 * u,
            ),
          ] else
            // No offers in range: a proper message card instead of a
            // dead Directions button.
            Container(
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
              padding: EdgeInsets.all(16 * u),
              child: Row(
                children: <Widget>[
                  Icon(Icons.search_off, size: 26 * u, color: _kMuted),
                  SizedBox(width: 12 * u),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'No offers nearby yet',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 16 * u,
                            color: _kInk,
                          ),
                        ),
                        SizedBox(height: 3 * u),
                        Text(
                          kCopyLiveOffersAreOutThere,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w500,
                            fontSize: 13 * u,
                            height: 1.3,
                            color: _kMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  HomeOffer? _selectedOffer() {
    final List<HomeOffer> visible = _visibleOffers;
    if (visible.isEmpty) return null;
    for (final HomeOffer o in visible) {
      if (o.id == _selectedOfferId) return o;
    }
    return visible.first;
  }

  int get _activeFilterCount =>
      (_category != 'All' ? 1 : 0) + (_sort != _SortMode.nearest ? 1 : 0);

  Widget _tabItem(double u, _HomeTab tab, IconData icon, String label) {
    final bool active = _tab == tab;
    return Expanded(
      child: TapFeedback.link(
        onTap: () => setState(() {
          _tab = tab;
          // Explore opens on the full-screen Categories grid.
          if (tab == _HomeTab.explore) _extent = _SheetExtent.full;
        }),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            // Icon slot only — the yellow pill is the sliding layer
            // in the tab bar Stack behind all items.
            SizedBox(
              width: 58 * u,
              height: 30 * u,
              child: Center(
                child: Icon(icon, size: 21 * u, color: _kInk),
              ),
            ),
            SizedBox(height: 3 * u),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                fontSize: 12 * u,
                color: active ? _kInk : _kMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Saved tab (designs 1–2): header, Offers/Followed/Recent chips,
  /// then either the empty handler (big yellow bookmark tile, hint
  /// card, Browse CTA) or the saved list split into active offers and
  /// a greyed "No longer available" section with Remove ended offers.
  Widget _savedTab(double u) {
    final List<HomeOffer> saved =
        _offers.where((HomeOffer o) => _savedIds.contains(o.id)).toList()
          ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    final List<HomeOffer> active = saved
        .where((HomeOffer o) => !o.expired)
        .toList();
    final List<HomeOffer> ended = saved
        .where((HomeOffer o) => o.expired)
        .toList();

    Widget offerCard(HomeOffer o, int i) {
      return StaggerIn(
        delay: Duration(milliseconds: i < 8 ? i * 55 : 0),
        child: HomeOfferCard(
          u: u,
          offer: o,
          saved: true,
          selected: o.id == _selectedOfferId,
          onTap: () => _openOffer(o),
          onToggleSave: () => _toggleSaved(o),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(18 * u, 10 * u, 18 * u, 18 * u),
      children: <Widget>[
        Text(
          'Saved',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 30 * u,
            letterSpacing: -0.5 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 4 * u),
        Text(
          _signedInPhone != null
              ? 'Synced to your account'
              : 'Saved on this device',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w500,
            fontSize: 14.5 * u,
            color: _kMuted,
          ),
        ),
        SizedBox(height: 14 * u),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              _CategoryChip(
                u: u,
                label: 'Offers · ${saved.length}',
                selected: true,
                onTap: () {},
              ),
              SizedBox(width: 8 * u),
              _CategoryChip(
                u: u,
                label: 'Followed shops · $_followingCount',
                selected: false,
                onTap: _openFollowedShops,
              ),
              SizedBox(width: 8 * u),
              _CategoryChip(
                u: u,
                label: 'Recently viewed',
                selected: false,
                onTap: _openRecentlyViewed,
              ),
            ],
          ),
        ),
        SizedBox(height: 20 * u),
        if (saved.isEmpty)
          _savedEmpty(u)
        else ...<Widget>[
          for (int i = 0; i < active.length; i++) ...<Widget>[
            if (i > 0) SizedBox(height: 12 * u),
            offerCard(active[i], i),
          ],
          if (ended.isNotEmpty) ...<Widget>[
            SizedBox(height: 20 * u),
            _sectionLabel(u, 'NO LONGER AVAILABLE'),
            SizedBox(height: 10 * u),
            for (int i = 0; i < ended.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: 12 * u),
              offerCard(ended[i], active.length + i),
            ],
            SizedBox(height: 12 * u),
            TapFeedback.link(
              animate: false,
              onTap: () {
                for (final HomeOffer o in List<HomeOffer>.from(ended)) {
                  _toggleSaved(o);
                }
              },
              child: Text(
                'Remove ended offers',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w800,
                  fontSize: 15 * u,
                  color: _kOrange,
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  /// Saved empty handler (design 1): tilted yellow bookmark tile,
  /// heading, explainer, the "look for this bookmark" hint card and
  /// the Browse nearby offers CTA.
  Widget _savedEmpty(double u) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: Transform.rotate(
            angle: -0.06,
            child: Container(
              width: 118 * u,
              height: 118 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _kYellow,
                borderRadius: BorderRadius.circular(24 * u),
                border: Border.all(color: _kInk, width: 2 * u),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: _kInk,
                    offset: Offset(3 * u, 3 * u),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Icon(Icons.bookmark_border, size: 56 * u, color: _kInk),
            ),
          ),
        ),
        SizedBox(height: 22 * u),
        Text(
          kCopyNothingSavedYet,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 28 * u,
            letterSpacing: -0.5 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 8 * u),
        Text(
          'Tap the bookmark on any offer to keep it here. '
          'We’ll remind you before it ends, if you want.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w500,
            fontSize: 15 * u,
            height: 1.4,
            color: _kMuted,
          ),
        ),
        SizedBox(height: 18 * u),
        Container(
          decoration: BoxDecoration(
            color: _kTagBeige,
            borderRadius: BorderRadius.circular(16 * u),
          ),
          padding: EdgeInsets.all(14 * u),
          child: Row(
            children: <Widget>[
              Container(
                width: 44 * u,
                height: 44 * u,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: _kWhite,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.bookmark, size: 22 * u, color: _kOrange),
              ),
              SizedBox(width: 12 * u),
              Expanded(
                child: Text(
                  'Look for this on every offer card',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 15 * u,
                    color: _kInk,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 18 * u),
        SignInCta(
          label: 'Browse nearby offers',
          onTap: () => setState(() {
            _tab = _HomeTab.nearby;
            _extent = _SheetExtent.half;
          }),
          width: double.infinity,
          height: 52 * u,
          fontSize: 16 * u,
        ),
      ],
    );
  }

  Widget _sheetBody(double u) {
    switch (_tab) {
      case _HomeTab.you:
        return _youTab(u);
      case _HomeTab.saved:
        return _savedTab(u);
      case _HomeTab.nearby:
        return _offerList(u);
      case _HomeTab.explore:
        // Explore opens on the Categories grid (design
        // "10 _ Categories"); picking a tile filters the list below.
        return _category == 'All' ? _categoriesGrid(u) : _offerList(u);
    }
  }

  /// Explore header (design 2): title, subtitle, Filters / sort /
  /// Category dropdowns, active-filter chips and the count line.
  Widget _exploreHeader(double u, List<HomeOffer> visible) {
    final int inRadius = _offers
        .where((HomeOffer o) => o.distanceKm <= _radiusKm)
        .length;
    final String sortLabel = switch (_sort) {
      _SortMode.nearest => kSortLabels[0],
      _SortMode.ending => kSortLabels[1],
      _SortMode.discount => kSortLabels[2],
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(18 * u, 8 * u, 14 * u, 4 * u),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            kCopyAllOffers,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 30 * u,
              letterSpacing: -0.5 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 4 * u),
          Text(
            'Active offers within $_radiusLabel of $_locality',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
              fontSize: 14 * u,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 12 * u),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                _CategoryChip(
                  u: u,
                  label: _activeFilterCount > 0
                      ? 'Filters · $_activeFilterCount'
                      : 'Filters',
                  selected: _activeFilterCount > 0,
                  onTap: _openSortSheet,
                ),
                SizedBox(width: 8 * u),
                _CategoryChip(
                  u: u,
                  label: sortLabel,
                  selected: false,
                  onTap: _openSortSheet,
                ),
                SizedBox(width: 8 * u),
                _CategoryChip(
                  u: u,
                  label: 'Category',
                  selected: false,
                  onTap: _openCategorySheet,
                ),
                SizedBox(width: 8 * u),
                _CategoryChip(
                  u: u,
                  label: 'Trending',
                  selected: false,
                  onTap: _openTrending,
                ),
                SizedBox(width: 8 * u),
                _CategoryChip(
                  u: u,
                  label: 'Ending soon',
                  selected: false,
                  onTap: _openEndingSoon,
                ),
              ],
            ),
          ),
          if (_category != 'All' || _sort != _SortMode.nearest) ...<Widget>[
            SizedBox(height: 10 * u),
            Row(
              children: <Widget>[
                if (_category != 'All')
                  _ActiveFilterChip(
                    u: u,
                    label: _category,
                    onClear: () => setState(() => _category = 'All'),
                  ),
                if (_category != 'All') SizedBox(width: 8 * u),
                TapFeedback.link(
                  onTap: () => setState(() {
                    _category = 'All';
                    _sort = _SortMode.nearest;
                  }),
                  child: Text(
                    'Clear all',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 14 * u,
                      color: _kOrange,
                    ),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: 10 * u),
          Text(
            '${visible.length} of $inRadius offers · sorted by ${sortLabel.toLowerCase()}',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
              fontSize: 13 * u,
              color: _kMuted,
            ),
          ),
        ],
      ),
    );
  }

  void _openCategorySheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kCream,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ListTile(
                leading: Icon(
                  _category == 'All' ? Icons.check : Icons.list,
                  color: _kInk,
                ),
                title: const Text('All categories'),
                onTap: () {
                  setState(() => _category = 'All');
                  Navigator.pop(sheetContext);
                },
              ),
              for (final String c in _categoryOptions)
                ListTile(
                  leading: Icon(
                    _category == c ? Icons.check : Icons.label_outline,
                    color: _kInk,
                  ),
                  title: Text(c),
                  onTap: () {
                    setState(() => _category = c);
                    Navigator.pop(sheetContext);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  /// Categories grid (design "10 _ Categories"): back button, title,
  /// subtitle with the live radius, a wide hero tile for the first
  /// category and two-column tiles after it. Each tile shows the
  /// category name, a "live offers" caption and the count of offers
  /// in that category within the radius. (The design's Bengali labels
  /// are deliberately omitted.) Tapping a tile filters Explore.
  Widget _categoriesGrid(double u) {
    final List<String> cats = _categoryOptions;
    int countFor(String c) => _offers
        .where(
          (HomeOffer o) =>
              o.category == c && o.distanceKm <= _radiusKm && !o.expired,
        )
        .length;
    return ListView(
      padding: EdgeInsets.fromLTRB(18 * u, 10 * u, 18 * u, 18 * u),
      children: <Widget>[
        Text(
          'Categories',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 34 * u,
            letterSpacing: -0.5 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 4 * u),
        Text(
          'Live offers in each, within $_radiusLabel',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w500,
            fontSize: 14.5 * u,
            color: _kMuted,
          ),
        ),
        SizedBox(height: 16 * u),
        if (cats.isNotEmpty) ...<Widget>[
          _categoryTile(u, cats.first, countFor(cats.first), hero: true),
          SizedBox(height: 10 * u),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10 * u,
              crossAxisSpacing: 10 * u,
              childAspectRatio: 1.18,
            ),
            itemCount: cats.length - 1,
            itemBuilder: (BuildContext context, int i) {
              final String c = cats[i + 1];
              return _categoryTile(u, c, countFor(c), hero: false);
            },
          ),
        ],
      ],
    );
  }

  /// Tile colours from the design, by category; unseen categories
  /// cycle through the same palette.
  ({Color bg, Color fg}) _tileColors(String category) {
    const Map<String, ({Color bg, Color fg})> palette =
        <String, ({Color bg, Color fg})>{
          'Food': (bg: Color(0xFFFF4B2B), fg: _kWhite),
          'Mishti': (bg: Color(0xFFFFC631), fg: _kInk),
          'Fashion': (bg: Color(0xFFFF8FBE), fg: _kInk),
          'Groceries': (bg: Color(0xFF17A34A), fg: _kWhite),
          'Electronics': (bg: Color(0xFF6C4CF1), fg: _kWhite),
          'Beauty': (bg: Color(0xFFFFC631), fg: _kInk),
          'Services': (bg: Color(0xFFFF4B2B), fg: _kWhite),
        };
    final ({Color bg, Color fg})? hit = palette[category];
    if (hit != null) return hit;
    const List<({Color bg, Color fg})> cycle = <({Color bg, Color fg})>[
      (bg: Color(0xFFFF4B2B), fg: _kWhite),
      (bg: Color(0xFFFFC631), fg: _kInk),
      (bg: Color(0xFFFF8FBE), fg: _kInk),
      (bg: Color(0xFF17A34A), fg: _kWhite),
      (bg: Color(0xFF6C4CF1), fg: _kWhite),
      (bg: Color(0xFF7FC8F8), fg: _kInk),
    ];
    final int index = _categories.indexOf(category);
    return cycle[(index < 0 ? category.hashCode : index) % cycle.length];
  }

  Widget _categoryTile(
    double u,
    String category,
    int count, {
    required bool hero,
  }) {
    final ({Color bg, Color fg}) colors = _tileColors(category);
    return TapFeedback.sticker(
      onTap: () => setState(() => _category = category),
      child: Container(
        height: hero ? 168 * u : null,
        decoration: BoxDecoration(
          color: colors.bg,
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
        child: Stack(
          children: <Widget>[
            Positioned(
              top: 12 * u,
              right: 16 * u,
              child: Text(
                '$count',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: (hero ? 40 : 30) * u,
                  color: colors.fg,
                ),
              ),
            ),
            Positioned(
              left: 16 * u,
              bottom: 14 * u,
              right: 16 * u,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w900,
                      fontSize: (hero ? 34 : 21) * u,
                      letterSpacing: -0.5 * u,
                      color: colors.fg,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    'live offers',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5 * u,
                      color: colors.fg,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Skeleton loading sheet (design): a header bar and three offer-card
  /// placeholders (tile + text lines) in flat tan on cream, shown while
  /// the first feed snapshot is in flight.
  Widget _loadingSheet(double u) {
    Widget bar(double widthFactor, double height) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: _kSkeleton,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: FractionallySizedBox(
          widthFactor: widthFactor,
          alignment: Alignment.centerLeft,
          child: const SizedBox.shrink(),
        ),
      );
    }

    Widget skeletonCard() {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 84 * u,
            height: 84 * u,
            decoration: BoxDecoration(
              color: _kSkeleton,
              borderRadius: BorderRadius.circular(14 * u),
            ),
          ),
          SizedBox(width: 14 * u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                bar(1.0, 16 * u),
                SizedBox(height: 8 * u),
                bar(0.6, 12 * u),
                SizedBox(height: 8 * u),
                bar(0.75, 20 * u),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      key: const Key('home-loading-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(18 * u, 12 * u, 14 * u, 4 * u),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(width: 200 * u, child: bar(1.0, 26 * u)),
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(18 * u, 10 * u, 18 * u, 16 * u),
            physics: const NeverScrollableScrollPhysics(),
            children: <Widget>[
              skeletonCard(),
              SizedBox(height: 12 * u),
              skeletonCard(),
              SizedBox(height: 12 * u),
              skeletonCard(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _offerList(double u, {String? emptyTitle, String? emptyBody}) {
    // First feed snapshot still in flight: skeleton sheet.
    if (_loading && _tab != _HomeTab.saved) return _loadingSheet(u);
    final List<HomeOffer> visible = _visibleOffers;
    final bool nearby = _tab == _HomeTab.nearby;
    // Empty-state copy resolved per situation (saved tab overrides via
    // emptyTitle/emptyBody): feed error, active filter, nearby, explore.
    final bool filterActive = _category != 'All';
    final String resolvedEmptyTitle =
        emptyTitle ??
        (_feedError && nearby
            ? kCopyCouldntLoadOffers
            : filterActive
            ? kCopyNoOffersMatchFilters
            : nearby
            ? 'No offers nearby yet.'
            : kCopyNothingToExplore);
    final String resolvedEmptyBody =
        emptyBody ??
        (_feedError && nearby
            ? kCopyCheckConnectionList
            : filterActive || nearby
            ? kCopyLiveOffersAreOutThere
            : kCopyTheFirstOffers);
    final bool showOfflineBanner = _offline && nearby && !_loading;
    final bool showLocationBanner = _locationOff && nearby;
    final bool showOfflineHeading = showOfflineBanner && visible.isNotEmpty;
    final bool showZeroState = nearby && visible.isEmpty && !_loading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showOfflineBanner || showLocationBanner)
          Padding(
            padding: EdgeInsets.fromLTRB(14 * u, 8 * u, 14 * u, 8 * u),
            child: _stateBanner(u, showOfflineBanner, showLocationBanner),
          ),
        if (_tab == _HomeTab.explore) _exploreHeader(u, visible),
        if (_tab != _HomeTab.explore)
          Padding(
            padding: EdgeInsets.fromLTRB(18 * u, 6 * u, 14 * u, 4 * u),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        nearby
                            ? showOfflineHeading
                                  ? 'Last seen nearby'
                                  : '${visible.length} offers nearby'
                            : _tab == _HomeTab.saved
                            ? kCopySavedOffers
                            : kCopyAllOffers,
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
                        nearby
                            ? showOfflineHeading
                                  ? 'Cached · may be out of date'
                                  : (_feedError
                                        ? kCopyCouldntLoadOffers
                                        : _feedLive
                                        ? 'Within $_radiusLabel · updated just now'
                                        : 'Loading offers near you…')
                            : _tab == _HomeTab.saved
                            ? kCopySavedToYourAccount
                            : kCopyNothingToExplore,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w500,
                          fontSize: 13 * u,
                          color: _kMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _StickerBox(
                  u: u,
                  onTap: _openSortSheet,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 14 * u,
                      vertical: 8 * u,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.list, size: 18 * u, color: _kInk),
                        SizedBox(width: 6 * u),
                        // Design label; tapping opens the sort sheet.
                        Text(
                          'All',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 14 * u,
                            color: _kInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: showZeroState
              ? _zeroOffersState(u)
              : visible.isEmpty
              ? _emptyState(u, resolvedEmptyTitle, resolvedEmptyBody)
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(14 * u, 8 * u, 14 * u, 16 * u),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => SizedBox(height: 12 * u),
                  itemBuilder: (BuildContext context, int i) {
                    final HomeOffer o = visible[i];
                    return StaggerIn(
                      // Only the first screenful staggers; further-down
                      // items appear instantly so fast scrolling never
                      // feels laggy.
                      delay: Duration(milliseconds: i < 8 ? i * 55 : 0),
                      child: HomeOfferCard(
                        u: u,
                        offer: o,
                        saved: _savedIds.contains(o.id),
                        selected: o.id == _selectedOfferId,
                        onTap: () => _openOffer(o),
                        onToggleSave: () => _toggleSaved(o),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Offline / location-off banner above the sheet list (designs:
  /// offline-cached home + chosen-area home). Retry resubscribes the
  /// feed; Settings deep-links to app settings.
  Widget _stateBanner(double u, bool offline, bool locationOff) {
    final String text = offline
        ? 'You’re offline. Showing results saved'
              '${_lastSeenAt != null ? ' at ${_fmtTimeOfDay(_lastSeenAt!)}' : ''} — offers may have changed.'
        : 'Location is off — showing offers around your chosen area.';
    return Container(
      padding: EdgeInsets.all(14 * u),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE1E1),
        borderRadius: BorderRadius.circular(16 * u),
        border: Border.all(color: _kInk, width: 1.6 * u),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            offline ? Icons.wifi_off : Icons.location_off_outlined,
            size: 20 * u,
            color: _kInk,
          ),
          SizedBox(width: 12 * u),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 14.5 * u,
                height: 1.35,
                color: _kInk,
              ),
            ),
          ),
          SizedBox(width: 10 * u),
          TapFeedback.link(
            animate: false,
            onTap: offline
                ? _subscribeFeed
                : () async {
                    await ph.openAppSettings();
                    await _probeStates();
                  },
            child: Text(
              offline ? 'Retry' : 'Settings',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 14.5 * u,
                color: _kInk,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtTimeOfDay(DateTime t) {
    final DateTime local = t.toLocal();
    final int h24 = local.hour;
    final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final String ampm = h24 >= 12 ? 'PM' : 'AM';
    return '$h12:${local.minute.toString().padLeft(2, '0')} $ampm';
  }

  /// Zero-offers state (design): tilted "0" tile, Expand-to-5-km
  /// CTA (persists), Change location.
  Widget _zeroOffersState(double u) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24 * u),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Transform.rotate(
                        angle: -0.05,
                        child: Container(
                          width: 104 * u,
                          height: 104 * u,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _kYellow,
                            borderRadius: BorderRadius.circular(24 * u),
                            border: Border.all(color: _kInk, width: 2 * u),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: _kInk,
                                offset: Offset(3 * u, 3 * u),
                                blurRadius: 0,
                              ),
                            ],
                          ),
                          child: Text(
                            '0',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w900,
                              fontSize: 44 * u,
                              color: _kInk,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 20 * u),
                    Text(
                      'No active offers\nwithin $_radiusLabel.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 28 * u,
                        height: 1.12,
                        letterSpacing: -0.5 * u,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 10 * u),
                    Text(
                      'Shops near $_locality haven’t posted anything live '
                      'right now. Widen the search or try another area.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w400,
                        fontSize: 15 * u,
                        height: 1.4,
                        color: _kMuted,
                      ),
                    ),
                    SizedBox(height: 20 * u),
                    SignInCta(
                      label: 'Expand to 5 km',
                      icon: Icons.add,
                      width: double.infinity,
                      height: 56 * u,
                      fontSize: 17 * u,
                      onTap: () {
                        setState(() {
                          _radiusKm = 5;
                          _selectedOfferId = null;
                        });
                        _subscribeFeed();
                        unawaited(
                          saveLocationSetup(
                            locality: _locality,
                            radiusKm: 5,
                            fix: _fix,
                          ),
                        );
                      },
                    ),
                    SizedBox(height: 12 * u),
                    SignInCta(
                      label: 'Change location',
                      icon: Icons.location_on_outlined,
                      width: double.infinity,
                      height: 56 * u,
                      fontSize: 17 * u,
                      filled: false,
                      onTap: _editLocation,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _emptyState(double u, String? title, String? body) {
    // Centred when there's room; scrollable when the sheet is still
    // animating to a taller snap point (body swaps instantly, height
    // catches up over 300ms — a plain Column would overflow then).
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24 * u),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.search_off, size: 40 * u, color: _kMuted),
                    SizedBox(height: 12 * u),
                    Text(
                      title ?? kCopyNothingToExplore,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 18 * u,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 6 * u),
                    Text(
                      body ?? kCopyOffersLandHere,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w500,
                        fontSize: 14 * u,
                        height: 1.35,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _youTab(double u) {
    // Profile design appears only when signed in; guests keep the
    // sign-in prompt card.
    if (_signedInPhone == null) {
      return ListView(
        padding: EdgeInsets.all(18 * u),
        children: <Widget>[
          _youTitle(u),
          SizedBox(height: 10 * u),
          _StickerBox(
            u: u,
            child: Padding(
              padding: EdgeInsets.all(16 * u),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    kCopyBrowsingAsGuest,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 17 * u,
                      color: _kInk,
                    ),
                  ),
                  SizedBox(height: 6 * u),
                  Text(
                    kCopyGuestCopy,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 14 * u,
                      height: 1.4,
                      color: _kMuted,
                    ),
                  ),
                  SizedBox(height: 14 * u),
                  TapFeedback.sticker(
                    onTap: () async {
                      final bool? ok = await Navigator.of(context).push<bool>(
                        MaterialPageRoute<bool>(
                          builder: (_) => SignInScreen(
                            phoneAuthService: widget.phoneAuthService,
                            subtitle: 'Sign in to save offers to your account and claim coupons at the counter.',
                          ),
                        ),
                      );
                      if (!mounted) return;
                      if (ok == true) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Signed in. Welcome to NearZoop!'),
                            backgroundColor: _kInk,
                          ),
                        );
                      }
                    },
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 22 * u,
                        vertical: 11 * u,
                      ),
                      decoration: BoxDecoration(
                        color: _kOrange,
                        borderRadius: BorderRadius.circular(14 * u),
                        border: Border.all(color: _kInk, width: 1.8 * u),
                      ),
                      child: Text(
                        kCopySignInButton,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 15 * u,
                          color: _kWhite,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return _signedInProfile(u);
  }

  Widget _youTitle(double u) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            'You',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 26 * u,
              color: _kInk,
            ),
          ),
        ),
        TapFeedback.pill(
          onTap: _openSettings,
          child: Container(
            width: 44 * u,
            height: 44 * u,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _kWhite,
              shape: BoxShape.circle,
              border: Border.all(color: _kInk, width: 1.8 * u),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: _kInk,
                  offset: Offset(2 * u, 2 * u),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Icon(Icons.settings, size: 20 * u, color: _kInk),
          ),
        ),
      ],
    );
  }

  void _comingSoon(String what) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$what is coming soon.'), backgroundColor: _kInk),
    );
  }

  /// Signed-in profile (design): yellow identity card (masked phone —
  /// the only real identity data phone auth gives us), stats row with
  /// the live saved count, Activity and Preferences menu cards.
  Widget _signedInProfile(double u) {
    final String phone = _signedInPhone!;
    final String digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final String national = digits.length > 10
        ? digits.substring(digits.length - 10)
        : digits;
    final String masked = '+91 ${maskNationalNumber(national)}';
    return ListView(
      padding: EdgeInsets.all(18 * u),
      children: <Widget>[
        // Identity card
        Container(
          decoration: BoxDecoration(
            color: _kYellow,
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
          padding: EdgeInsets.all(16 * u),
          child: Row(
            children: <Widget>[
              Container(
                width: 56 * u,
                height: 56 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kOrange,
                  borderRadius: BorderRadius.circular(16 * u),
                  border: Border.all(color: _kInk, width: 2 * u),
                ),
                // ClipRRect: a Container's border radius does not clip
                // its child — without this the photo's square corners
                // poke over the rounded tile.
                child: (_profile?.photoUrl ?? '').isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(14 * u),
                        child: CachedAppImage(
                          url: _profile!.photoUrl!,
                          width: 56 * u,
                          height: 56 * u,
                          fit: BoxFit.cover,
                          errorWidget: _avatarInitial(u),
                        ),
                      )
                    : _avatarInitial(u),
              ),
              SizedBox(width: 14 * u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      (_profile?.name ?? '').isNotEmpty
                          ? _profile!.name!
                          : masked,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 20 * u,
                        letterSpacing: -0.3 * u,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 2 * u),
                    Text(
                      (_profile?.name ?? '').isNotEmpty ? masked : 'Signed in',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5 * u,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ),
              ),
              TapFeedback.pill(
                onTap: () async {
                  final bool? saved = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => EditProfileScreen(
                        phoneNumber: _signedInPhone!,
                        initialName: _profile?.name ?? '',
                        initialEmail: _profile?.email ?? '',
                        initialPhotoUrl: _profile?.photoUrl ?? '',
                        dataService: _data,
                      ),
                    ),
                  );
                  if (!mounted || saved != true) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Profile saved.'),
                      backgroundColor: _kInk,
                    ),
                  );
                },
                child: Container(
                  width: 44 * u,
                  height: 44 * u,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _kWhite,
                    shape: BoxShape.circle,
                    border: Border.all(color: _kInk, width: 1.8 * u),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: _kInk,
                        offset: Offset(2 * u, 2 * u),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: Icon(Icons.edit_outlined, size: 20 * u, color: _kInk),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 16 * u),
        // Stats row: Saved is live; Coupons/Following are live
        // counts from their streams when signed in (0 for guests).
        Row(
          children: <Widget>[
            Expanded(
              child: _statCard(
                u,
                Icons.bookmark_border,
                '${_savedIds.length}',
                'Saved',
                onTap: () => setState(() {
                  _tab = _HomeTab.saved;
                  _extent = _SheetExtent.full;
                }),
              ),
            ),
            SizedBox(width: 10 * u),
            Expanded(
              child: _statCard(
                u,
                Icons.confirmation_number_outlined,
                '$_couponCount',
                'Coupons',
                onTap: _openMyCoupons,
              ),
            ),
            SizedBox(width: 10 * u),
            Expanded(
              child: _statCard(
                u,
                Icons.storefront_outlined,
                '$_followingCount',
                'Following',
                onTap: _openFollowedShops,
              ),
            ),
          ],
        ),
        SizedBox(height: 22 * u),
        _sectionLabel(u, 'ACTIVITY'),
        SizedBox(height: 10 * u),
        _menuCard(u, <Widget>[
          _profileRow(
            u,
            Icons.history,
            'Recently viewed',
            null,
            _openRecentlyViewed,
          ),
          _profileRow(
            u,
            Icons.check,
            'Redemption history',
            'Only shop-verified redemptions',
            _openRedemptions,
          ),
          _profileRow(
            u,
            Icons.account_balance_wallet_outlined,
            'My savings',
            null,
            _openSavings,
          ),
          _profileRow(
            u,
            Icons.people_outline,
            'Invite friends',
            null,
            () => _comingSoon('Inviting friends'),
          ),
        ]),
        SizedBox(height: 22 * u),
        _sectionLabel(u, 'PREFERENCES'),
        SizedBox(height: 10 * u),
        _menuCard(u, <Widget>[
          _profileRow(
            u,
            Icons.notifications_none,
            'Notifications',
            'Nearby offers, expiry reminders',
            _openNotificationSettings,
          ),
          _profileRow(
            u,
            Icons.auto_awesome_outlined,
            'Interests',
            _category == 'All' ? 'All nearby offers' : _category,
            _openForYou,
          ),
        ]),
        SizedBox(height: 22 * u),
        TapFeedback.sticker(
          onTap: () async {
            // Stop push delivery to this device for this account.
            unawaited(PushService.instance.unregisterForUser(_data?.uid));
            await _data?.signOut();
            if (!mounted) return;
            setState(() {
              _signedInPhone = null;
              _profile = null;
              _unreadCount = 0;
              _couponCount = 0;
              _followingCount = 0;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Signed out. Browsing as guest.'),
                backgroundColor: _kInk,
              ),
            );
          },
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 22 * u, vertical: 11 * u),
            decoration: BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.circular(14 * u),
              border: Border.all(color: _kInk, width: 1.8 * u),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: _kInk,
                  offset: Offset(3 * u, 3 * u),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Text(
              'Sign out',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 15 * u,
                color: _kInk,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _avatarInitial(double u) {
    final String name = (_profile?.name ?? '').trim();
    return Text(
      name.isNotEmpty ? name[0].toUpperCase() : 'N',
      style: TextStyle(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w900,
        fontSize: 28 * u,
        color: _kWhite,
      ),
    );
  }

  Widget _statCard(
    double u,
    IconData icon,
    String count,
    String label, {
    required VoidCallback onTap,
  }) {
    return TapFeedback.sticker(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(14 * u),
        decoration: BoxDecoration(
          color: _kWhite,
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, size: 20 * u, color: _kInk),
            SizedBox(height: 8 * u),
            Text(
              count,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w900,
                fontSize: 26 * u,
                color: _kInk,
              ),
            ),
            SizedBox(height: 2 * u),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w600,
                fontSize: 13 * u,
                color: _kMuted,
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

  Widget _menuCard(double u, List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(18 * u),
        border: Border.all(color: _kInk, width: 2 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < rows.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: 1, color: Color(0xFFE7DCC2)),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _profileRow(
    double u,
    IconData icon,
    String title,
    String? subtitle,
    VoidCallback onTap,
  ) {
    return TapFeedback.link(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(14 * u),
        child: Row(
          children: <Widget>[
            Container(
              width: 48 * u,
              height: 48 * u,
              decoration: BoxDecoration(
                color: _kTagBeige,
                borderRadius: BorderRadius.circular(14 * u),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22 * u, color: _kInk),
            ),
            SizedBox(width: 14 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 16 * u,
                      color: _kInk,
                    ),
                  ),
                  if (subtitle != null) ...<Widget>[
                    SizedBox(height: 2 * u),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w500,
                        fontSize: 13 * u,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20 * u, color: _kMuted),
          ],
        ),
      ),
    );
  }
}

/// White sticker box with the hard ink offset shadow used across the design.
class _StickerBox extends StatelessWidget {
  const _StickerBox({required this.u, required this.child, this.onTap});

  final double u;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget box = Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14 * u),
        border: Border.all(color: _kInk, width: 1.8 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      child: child,
    );
    return TapFeedback.sticker(onTap: onTap, child: box);
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({
    required this.u,
    required this.icon,
    required this.onTap,
    this.badge = 0,
  });

  final double u;
  final IconData icon;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        _StickerBox(
          u: u,
          onTap: onTap,
          child: SizedBox(
            width: 48 * u,
            height: 48 * u,
            child: Icon(icon, size: 23 * u, color: _kInk),
          ),
        ),
        if (badge > 0)
          Positioned(
            right: -5 * u,
            top: -5 * u,
            child: Container(
              constraints: BoxConstraints(minWidth: 20 * u, minHeight: 20 * u),
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(horizontal: 4 * u),
              decoration: BoxDecoration(
                color: _kOrange,
                shape: badge > 9 ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: badge > 9 ? BorderRadius.circular(10 * u) : null,
                border: Border.all(color: _kInk, width: 1.4 * u),
              ),
              child: Text(
                '$badge',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 11 * u,
                  color: _kWhite,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({
    required this.u,
    required this.icon,
    required this.onTap,
  });

  final double u;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
              offset: Offset(2 * u, 2 * u),
              blurRadius: 0,
            ),
          ],
        ),
        child: Icon(icon, size: 22 * u, color: _kInk),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.u,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final double u;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TapFeedback.pill(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16 * u, vertical: 9 * u),
        decoration: BoxDecoration(
          color: selected ? _kInk : _kWhite,
          borderRadius: BorderRadius.circular(22 * u),
          border: Border.all(color: _kInk, width: 1.8 * u),
          boxShadow: selected
              ? null
              : <BoxShadow>[
                  BoxShadow(
                    color: _kInk,
                    offset: Offset(2 * u, 2 * u),
                    blurRadius: 0,
                  ),
                ],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
            fontSize: 14 * u,
            color: selected ? _kWhite : _kInk,
          ),
        ),
      ),
    );
  }
}

/// Yellow active-filter chip with a clear (×) affordance (design 2).
class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({
    required this.u,
    required this.label,
    required this.onClear,
  });

  final double u;
  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TapFeedback.pill(
      onTap: onClear,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12 * u, vertical: 7 * u),
        decoration: BoxDecoration(
          color: _kYellow,
          borderRadius: BorderRadius.circular(16 * u),
          border: Border.all(color: _kInk, width: 1.6 * u),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 13 * u,
                color: _kInk,
              ),
            ),
            SizedBox(width: 6 * u),
            Icon(Icons.close, size: 14 * u, color: _kInk),
          ],
        ),
      ),
    );
  }
}

/// Speech-bubble price pill over the map (tail drawn by the rotated square).
class _MapPill extends StatelessWidget {
  const _MapPill({
    required this.label,
    required this.position,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Offset position;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    return Positioned(
      left: position.dx,
      top: position.dy,
      child: TapFeedback.pill(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: <Widget>[
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: 11 * u,
                vertical: 6 * u,
              ),
              decoration: BoxDecoration(
                color: selected ? _kYellow : _kWhite,
                borderRadius: BorderRadius.circular(15 * u),
                border: Border.all(color: _kInk, width: 1.7 * u),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: _kInk,
                    offset: Offset(2 * u, 2 * u),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 13 * u,
                  color: _kInk,
                ),
              ),
            ),
            Positioned(
              bottom: -5 * u,
              child: Transform.rotate(
                angle: 0.785398,
                child: Container(
                  width: 10 * u,
                  height: 10 * u,
                  decoration: BoxDecoration(
                    color: selected ? _kYellow : _kWhite,
                    border: Border(
                      right: BorderSide(color: _kInk, width: 1.7 * u),
                      bottom: BorderSide(color: _kInk, width: 1.7 * u),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Offer card shared by Home and Search results.
class HomeOfferCard extends StatelessWidget {
  const HomeOfferCard({
    super.key,
    required this.u,
    required this.offer,
    required this.saved,
    required this.selected,
    required this.onTap,
    required this.onToggleSave,
  });

  final double u;
  final HomeOffer offer;
  final bool saved;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  String get _distanceLabel {
    if (offer.distanceKm < 1) {
      return '${(offer.distanceKm * 1000).round()} m';
    }
    return '${offer.distanceKm.toStringAsFixed(1)} km';
  }

  @override
  Widget build(BuildContext context) {
    return TapFeedback.sticker(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(18 * u),
          border: Border.all(
            color: selected ? _kOrange : _kInk,
            width: (selected ? 2.6 : 1.8) * u,
          ),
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
            // Colored deal tile.
            Container(
              width: 84 * u,
              height: 84 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: offer.expired
                    ? const Color(0xFFD9D9D2)
                    : offer.tileColor,
                borderRadius: BorderRadius.circular(12 * u),
                border: Border.all(color: _kInk, width: 1.6 * u),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    offer.tileLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w900,
                      fontSize: 27 * u,
                      letterSpacing: -0.5 * u,
                      color: offer.expired
                          ? const Color(0xFF8A8578)
                          : offer.tileForeground,
                    ),
                  ),
                  Text(
                    offer.tileSub,
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontWeight: FontWeight.w500,
                      fontSize: 10 * u,
                      letterSpacing: 1.2 * u,
                      color: offer.expired
                          ? const Color(0xFF8A8578)
                          : offer.tileForeground,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 12 * u),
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
                            fontSize: 16 * u,
                            height: 1.15,
                            color: offer.expired ? _kMuted : _kInk,
                          ),
                        ),
                      ),
                      TapFeedback.pill(
                        onTap: onToggleSave,
                        child: Container(
                          width: 34 * u,
                          height: 34 * u,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: saved ? _kTagBeige : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            saved ? Icons.bookmark : Icons.bookmark_border,
                            size: 20 * u,
                            color: saved ? _kOrange : _kMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 3 * u),
                  Row(
                    children: <Widget>[
                      Icon(Icons.storefront, size: 15 * u, color: _kMuted),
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
                      _Tag(
                        u: u,
                        bg: _kTagBeige,
                        fg: _kInk,
                        icon: Icons.location_on_outlined,
                        label: _distanceLabel,
                      ),
                      if (offer.expired)
                        _Tag(
                          u: u,
                          bg: const Color(0xFFFFE3E3),
                          fg: const Color(0xFFD92D20),
                          label: 'Expired',
                          bold: true,
                        )
                      else
                        _Tag(
                          u: u,
                          bg: _kTagAmberBg,
                          fg: _kAmberText,
                          icon: Icons.schedule,
                          label: offer.endsLabel,
                          bold: true,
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
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.u,
    required this.bg,
    required this.fg,
    this.icon,
    required this.label,
    this.bold = false,
  });

  final double u;
  final Color bg;
  final Color fg;
  final IconData? icon;
  final String label;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9 * u, vertical: 5 * u),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11 * u),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13 * u, color: fg),
            SizedBox(width: 4 * u),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              fontSize: 12 * u,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed red radius ellipse for the static design-map mock (the real
/// map draws the same circle as a GeoJSON line layer). Drawn as short
/// dashes around the ellipse, like the design's ring.
class _HomeDashedCirclePainter extends CustomPainter {
  const _HomeDashedCirclePainter({
    required this.center,
    required this.rx,
    required this.ry,
  });

  final Offset center;
  final double rx;
  final double ry;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = _kOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    // Dashed ellipse drawn parametrically in device space, so the
    // stroke width stays constant (a scaled canvas would fatten it).
    const int segments = 72;
    for (int i = 0; i < segments; i += 2) {
      final double a0 = i / segments * 2 * math.pi;
      final double a1 = (i + 1) / segments * 2 * math.pi;
      canvas.drawLine(
        Offset(center.dx + rx * math.cos(a0), center.dy + ry * math.sin(a0)),
        Offset(center.dx + rx * math.cos(a1), center.dy + ry * math.sin(a1)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HomeDashedCirclePainter old) =>
      old.center != center || old.rx != rx || old.ry != ry;
}
