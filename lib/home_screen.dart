import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'home_screen_copy.dart';
import 'location_selection_screen.dart';
import 'location_service.dart';
import 'data_service.dart';
import 'phone_auth_service.dart';
import 'search_screen.dart';
import 'sign_in_screen.dart';
import 'widgets/app_motion.dart';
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

  HomeOffer copyWith({bool? saved}) => HomeOffer(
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
  );
}

const Color _kInk = Color(0xFF1B1A17);
const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kYellow = Color(0xFFFFC631);
const Color _kTagBeige = Color(0xFFFFEFD2);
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
    offsetKm: Offset(0.8, 0.15),
    discount: 33,
  ),
];

typedef HomeOfferLoader = Future<List<HomeOffer>> Function();

enum _HomeTab { nearby, explore, saved, you }

enum _SortMode { nearest, ending, discount }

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
  ];

  _HomeTab _tab = _HomeTab.nearby;
  String _category = 'All';

  /// Bottom-sheet snap state: false = peek (map-first, selected offer),
  /// true = raised (full list). Drag the handle to switch (see
  /// [_sheetTop] / [_onHandlePanEnd]).
  bool _raised = false;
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
  StreamSubscription<Set<String>>? _savedSub;
  StreamSubscription<String?>? _phoneSub;
  String? _signedInPhone;
  bool _feedLive = false;
  bool _feedError = false;

  @override
  void initState() {
    super.initState();
    _fix = widget.fix ?? _fallbackFix;
    _locality = widget.locality;
    for (final HomeOffer o in kSampleOffers) {
      if (o.saved) _savedIds.add(o.id);
    }
    if (widget.offers != null) {
      _offers = widget.offers!;
    } else if (widget.offerLoader != null) {
      widget.offerLoader!()
          .then((List<HomeOffer> loaded) {
            if (!mounted || loaded.isEmpty) return;
            setState(() => _offers = loaded);
          })
          .catchError((Object _) {
            // Keep the sample set — the sheet must never flash a false empty.
          });
    } else {
      _startLiveData();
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
      // Firebase not available (widget tests, desktop dev) — keep the
      // sample set and skip the live subscriptions.
      return;
    }
    _data = data;
    await data.ensureSignedIn();
    if (!mounted) return;
    // Initial identity, then live updates (phone sign-in links the
    // anonymous uid, so saved offers carry over).
    _signedInPhone = data.signedInPhone;
    _phoneSub = data.watchSignedInPhone().listen((String? phone) {
      if (!mounted) return;
      setState(() => _signedInPhone = phone);
      if (phone != null) {
        _resubscribeSaved();
      }
    });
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

  void _subscribeFeed() {
    _feedSub?.cancel();
    _feedSub = _data
        ?.watchFeed(fixLat: _fix.latitude, fixLng: _fix.longitude)
        .listen(
          (List<HomeOffer> offers) {
            if (!mounted) return;
            setState(() {
              _offers = offers;
              _feedLive = true;
              _feedError = false;
            });
          },
          onError: (Object _) {
            if (!mounted) return;
            setState(() => _feedError = true);
          },
        );
  }

  @override
  void dispose() {
    _feedSub?.cancel();
    _savedSub?.cancel();
    _phoneSub?.cancel();
    _data?.dispose();
    super.dispose();
  }

  String get _radiusLabel {
    final double km = widget.radiusKm;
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
      counts[o.category] = (counts[o.category] ?? 0) + 1;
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
    Iterable<HomeOffer> list = _offers.where(_matches);
    if (_tab == _HomeTab.nearby) {
      list = list.where((HomeOffer o) => o.distanceKm <= widget.radiusKm);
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

  Future<void> _openSearch() async {
    final String? pickedId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => SearchScreen(
          locality: _locality,
          radiusKm: widget.radiusKm,
          offers: _offers,
          savedIds: _savedIds,
          onToggleSave: _toggleSaved,
        ),
      ),
    );
    if (!mounted || pickedId == null) return;
    setState(() {
      _selectedOfferId = pickedId;
      _tab = _HomeTab.nearby;
      _raised = true;
    });
  }

  void _editLocation() {
    if (widget.onEditLocation != null) {
      widget.onEditLocation!();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => LocationSelectionScreen(
          initialFix: _fix,
          initialRadiusKm: widget.radiusKm,
        ),
      ),
    );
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

  /// Handle drag: follow the finger live, then snap on release —
  /// fling velocity wins, otherwise the nearest snap point. Dragging
  /// down → peek (map-first), up → raised (full list).
  void _onHandlePanStart(DragStartDetails _) {
    setState(() => _dragging = true);
  }

  void _onHandlePanUpdate(DragUpdateDetails details) {
    setState(() => _dragDy += details.delta.dy);
  }

  void _onHandlePanEnd(
    DragEndDetails details,
    double peekTop,
    double raisedTop,
  ) {
    final double velocity = details.velocity.pixelsPerSecond.dy;
    final double currentTop = (_raised ? raisedTop : peekTop) + _dragDy;
    final double midpoint = (peekTop + raisedTop) / 2;
    setState(() {
      if (velocity > 250) {
        _raised = false;
      } else if (velocity < -250) {
        _raised = true;
      } else {
        _raised = currentTop < midpoint;
      }
      _dragging = false;
      _dragDy = 0;
    });
  }

  Future<void> _openDirections(HomeOffer offer) async {
    // Destination = the fix + the offer's east/north offset.
    final double lat = _fix.latitude + offer.offsetKm.dy / 111.32;
    final double lng = _fix.longitude +
        offer.offsetKm.dx /
            (111.32 *
                math.max(math.cos(_fix.latitude * math.pi / 180), 0.01));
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
            // ---- Map canvas ----
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: mapHeight,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: <Widget>[
                  Positioned.fill(
                    child: widget.useRealMap
                        ? NearZoopMap(fix: _fix, radiusKm: widget.radiusKm)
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
                                      mapHeight * 0.87,
                                    ),
                                    rx:
                                        MediaQuery.sizeOf(context).width *
                                        0.425,
                                    ry: mapHeight * 0.32,
                                  ),
                                ),
                              ),
                              Positioned(
                                left:
                                    MediaQuery.sizeOf(context).width * 0.513 -
                                    11 * u,
                                top: mapHeight * 0.87 - 11 * u,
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
                  // Offer price pills scattered inside the radius.
                  for (final HomeOffer o in _offers)
                    _MapPill(
                      label: o.pinLabel,
                      position: _pillPosition(o, u, mapHeight),
                      selected: o.id == _selectedOfferId,
                      onTap: () => setState(() => _selectedOfferId = o.id),
                    ),
                  // Map-side round buttons (re-fix / raise the sheet).
                  Positioned(
                    right: 14 * u,
                    top: mapHeight * 0.52,
                    child: _RoundMapButton(
                      u: u,
                      icon: Icons.my_location,
                      onTap: _refix,
                    ),
                  ),
                  Positioned(
                    right: 14 * u,
                    top: mapHeight * 0.52 + 54 * u,
                    child: _RoundMapButton(
                      u: u,
                      icon: Icons.map_outlined,
                      onTap: () => setState(() => _raised = !_raised),
                    ),
                  ),
                ],
              ),
            ),

            // ---- Top chrome ----
            // Raised: location chip + search + bell. Peek (design 1):
            // back button + "locality · radius · N offers" pill.
            Positioned(
              left: 14 * u,
              right: 14 * u,
              top: topInset + 10 * u,
              child: _raised
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: _StickerBox(
                            u: u,
                            onTap: _editLocation,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14 * u,
                                vertical: 10 * u,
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
                                          'YOUR LOCATION',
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
                                                overflow: TextOverflow.ellipsis,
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
                          badge: widget.notificationCount,
                          onTap: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  widget.notificationCount > 0
                                      ? '${widget.notificationCount} new offers near $_locality'
                                      : 'No new notifications',
                                ),
                                backgroundColor: _kInk,
                              ),
                            );
                          },
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        _RoundMapButton(
                          u: u,
                          icon: Icons.arrow_back_ios_new,
                          onTap: _editLocation,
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

            // ---- Category pills (peek state, on the map) ----
            if (!_raised)
              Positioned(
                left: 0,
                right: 0,
                top: topInset + 82 * u,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: 14 * u),
                  child: Row(
                    children: <Widget>[
                      // Filters lead pill (design 1): opens the sort sheet.
                      _CategoryChip(
                        u: u,
                        label: _activeFilterCount > 0
                            ? 'Filters · $_activeFilterCount'
                            : 'Filters',
                        selected: _activeFilterCount > 0,
                        onTap: _openSortSheet,
                      ),
                      SizedBox(width: 8 * u),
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

            // ---- Bottom sheet: peek (selected offer) <-> raised (list) ----
            Builder(
              builder: (BuildContext context) {
                final double peekTop = mapHeight - 26 * u;
                final double raisedTop = size.height * 0.14;
                final double sheetTop =
                    ((_raised ? raisedTop : peekTop) + _dragDy).clamp(
                      raisedTop,
                      peekTop,
                    );
                final Widget sheet = Container(
                  decoration: BoxDecoration(
                    color: _kCream,
                    border: Border.all(color: _kInk, width: 2 * u),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(26 * u),
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      _sheetHandle(u, peekTop, raisedTop),
                      if (_raised)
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
                    bottom: _raised ? tabBarHeight : 0,
                    child: sheet,
                  );
                }
                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  left: 0,
                  right: 0,
                  top: sheetTop,
                  bottom: _raised ? tabBarHeight : 0,
                  child: sheet,
                );
              },
            ),

            // ---- Bottom tab bar (raised state only; peek is map-first) ----
            if (_raised)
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
                  child: Row(
                    children: <Widget>[
                      _tabItem(u, _HomeTab.nearby, Icons.location_on, 'Nearby'),
                      _tabItem(u, _HomeTab.explore, Icons.grid_view, 'Explore'),
                      _tabItem(
                        u,
                        _HomeTab.saved,
                        Icons.bookmark_border,
                        'Saved',
                      ),
                      _tabItem(u, _HomeTab.you, Icons.person_outline, 'You'),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Offset _pillPosition(HomeOffer o, double u, double mapHeight) {
    final Size size = MediaQuery.sizeOf(context);
    final double centerX = size.width / 2;
    final double centerY = mapHeight * 0.56;
    final double pxPerKm = (size.width * 0.92) / (2 * widget.radiusKm);
    final double x = centerX + o.offsetKm.dx * pxPerKm;
    final double y = centerY - o.offsetKm.dy * pxPerKm;
    return Offset(
      x.clamp(36 * u, size.width - 36 * u),
      y.clamp(120 * u, mapHeight - 30 * u),
    );
  }

  /// Drag handle: drag down → peek, drag up → raised; a plain tap
  /// toggles (same as before).
  Widget _sheetHandle(double u, double peekTop, double raisedTop) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: _onHandlePanStart,
      onPanUpdate: _onHandlePanUpdate,
      onPanEnd: (DragEndDetails d) => _onHandlePanEnd(d, peekTop, raisedTop),
      onTap: () => setState(() => _raised = !_raised),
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
          SizedBox(height: 12 * u),
          SignInCta(
            label: 'Directions · Google Maps',
            onTap: selected == null ? null : () => _openDirections(selected),
            icon: Icons.navigation_outlined,
            width: double.infinity,
            height: 52 * u,
            fontSize: 16 * u,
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
        onTap: () => setState(() => _tab = tab),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              width: active ? 58 * u : 44 * u,
              height: 30 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? _kYellow : Colors.transparent,
                borderRadius: BorderRadius.circular(18 * u),
                border: active
                    ? Border.all(color: _kInk, width: 1.6 * u)
                    : null,
              ),
              child: Icon(icon, size: 21 * u, color: _kInk),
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

  Widget _sheetBody(double u) {
    switch (_tab) {
      case _HomeTab.you:
        return _youTab(u);
      case _HomeTab.saved:
        return _offerList(
          u,
          emptyTitle: kCopyNothingSavedYet,
          emptyBody: kCopyBookmarkAnOffer,
        );
      case _HomeTab.nearby:
      case _HomeTab.explore:
        return _offerList(u);
    }
  }

  /// Explore header (design 2): title, subtitle, Filters / sort /
  /// Category dropdowns, active-filter chips and the count line.
  Widget _exploreHeader(double u, List<HomeOffer> visible) {
    final int inRadius = _offers
        .where((HomeOffer o) => o.distanceKm <= widget.radiusKm)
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

  Widget _offerList(double u, {String? emptyTitle, String? emptyBody}) {
    final List<HomeOffer> visible = _visibleOffers;
    final bool nearby = _tab == _HomeTab.nearby;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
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
                            ? '${visible.length} offers nearby'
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
                            ? (_feedError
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
          child: visible.isEmpty
              ? _emptyState(u, emptyTitle, emptyBody)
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
                        onTap: () => setState(() => _selectedOfferId = o.id),
                        onToggleSave: () => _toggleSaved(o),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _emptyState(double u, String? title, String? body) {
    return Center(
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
    );
  }

  Widget _youTab(double u) {
    return ListView(
      padding: EdgeInsets.all(18 * u),
      children: <Widget>[
        Text(
          'You',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 26 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 10 * u),
        _StickerBox(
          u: u,
          child: Padding(
            padding: EdgeInsets.all(16 * u),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _signedInPhone != null ? 'Signed in' : kCopyBrowsingAsGuest,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 17 * u,
                    color: _kInk,
                  ),
                ),
                SizedBox(height: 6 * u),
                Text(
                  _signedInPhone != null
                      ? 'Signed in as $_signedInPhone. Your saved offers and claimed coupons stay tied to this number.'
                      : kCopyGuestCopy,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w500,
                    fontSize: 14 * u,
                    height: 1.4,
                    color: _kMuted,
                  ),
                ),
                SizedBox(height: 14 * u),
                if (_signedInPhone == null)
                  TapFeedback.sticker(
                    onTap: () async {
                      final bool? ok = await Navigator.of(context).push<bool>(
                        MaterialPageRoute<bool>(
                          builder: (_) => SignInScreen(
                            phoneAuthService: widget.phoneAuthService,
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
                if (_signedInPhone != null)
                  TapFeedback.sticker(
                    onTap: () async {
                      await _data?.signOut();
                      if (!mounted) return;
                      setState(() => _signedInPhone = null);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Signed out. Browsing as guest.'),
                          backgroundColor: _kInk,
                        ),
                      );
                    },
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 22 * u,
                        vertical: 11 * u,
                      ),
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
            ),
          ),
        ),
      ],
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
                color: offer.tileColor,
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
                      color: offer.tileForeground,
                    ),
                  ),
                  Text(
                    offer.tileSub,
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontWeight: FontWeight.w500,
                      fontSize: 10 * u,
                      letterSpacing: 1.2 * u,
                      color: offer.tileForeground,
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
                            color: _kInk,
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
    required this.icon,
    required this.label,
    this.bold = false,
  });

  final double u;
  final Color bg;
  final Color fg;
  final IconData icon;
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
          Icon(icon, size: 13 * u, color: fg),
          SizedBox(width: 4 * u),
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
