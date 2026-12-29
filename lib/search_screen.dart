import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kInk = Color(0xFF1B1A17);
const Color _kCream = Color(0xFFFFF5E1);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kDivider = Color(0xFFE3D9C4);
const Color _kClearBeige = Color(0xFFFFE3B3);

/// Offers that exist only in the search catalogue for now (the design's
/// second "saree" result). Merged with the offers handed in from Home;
/// deduped by id so a real feed can supersede them later.
const List<HomeOffer> _kSearchExtraOffers = <HomeOffer>[
  HomeOffer(
    id: 'search-lake-rd-hair-spa',
    title: 'Saree draping + hair spa at ₹699',
    shopName: 'Lake Rd Beauty Lounge',
    category: 'Fashion',
    tileLabel: '₹699',
    tileSub: 'HAIR SPA',
    tileColor: Color(0xFFFFC631),
    tileForeground: Color(0xFF1B1A17),
    distanceKm: 0.9,
    endsLabel: 'Ends 30 Oct',
    pinLabel: '₹699',
    discount: 0,
  ),
];

const List<String> _kDefaultRecents = <String>[
  'saree',
  'phuchka',
  'mobile cover',
  'Nolen Gur Sweets',
];

const List<String> _kPopular = <String>[
  'Puja sarees',
  'Rosogolla',
  'Kathi roll',
  'Smartphone',
  'Hair spa',
  'Atta',
  'Screen repair',
];

/// (label, count) shown on the browse cards — the design's counts.
const List<(String, int)> _kBrowseCategories = <(String, int)>[
  ('Food', 14),
  ('Mishti', 9),
  ('Fashion', 11),
  ('Groceries', 6),
];

/// Full-screen search — "5 _ Search _ recent_" / "5 _ Search _ results_".
///
/// Idle state: scope line, recent searches (per-item delete + Clear all),
/// popular-nearby chips and browse-category cards. Typing switches to the
/// results state: SHOPS and OFFERS sections, filtered live over [offers]
/// (plus [_kSearchExtraOffers]), honoring the radius scope unless the user
/// taps "Search all of Kolkata".
///
/// Tapping an offer pops it back to the caller as the route result.
/// Bookmark toggles update the local copy and call [onToggleSave] so Home's
/// Saved state stays in sync.
///
/// The fake status bar / phone frame in the design images are not
/// reproduced — the real system bar is transparent over the cream ground.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    this.locality = 'Gariahat',
    this.radiusKm = 2,
    required this.offers,
    this.savedIds,
    this.onToggleSave,
  });

  final String locality;
  final double radiusKm;
  final List<HomeOffer> offers;

  /// Initially-saved offer ids. Copied internally; the caller stays in sync
  /// through [onToggleSave].
  final Set<String>? savedIds;

  final ValueChanged<HomeOffer>? onToggleSave;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _ShopHit {
  const _ShopHit({
    required this.name,
    required this.category,
    required this.distanceKm,
    required this.activeOffers,
  });

  final String name;
  final String category;
  final double distanceKm;
  final int activeOffers;
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';
  bool _allKolkata = false;
  late List<String> _recents;
  late final Set<String> _savedIds;

  @override
  void initState() {
    super.initState();
    _recents = List<String>.from(_kDefaultRecents);
    _loadRecents();
    _savedIds = widget.savedIds != null
        ? Set<String>.from(widget.savedIds!)
        : widget.offers
            .where((HomeOffer o) => o.saved)
            .map((HomeOffer o) => o.id)
            .toSet();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Recent searches persist on-device (first launch falls back to the
  /// design's defaults). Keyed by uid when known so a later sign-in keeps
  /// its own history; the anonymous id is stable per install anyway.
  static const String _kRecentsKey = 'nz.searchRecents';

  Future<void> _loadRecents() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_kRecentsKey);
      if (raw == null || raw.isEmpty || !mounted) return;
      final dynamic decoded = jsonDecode(raw);
      if (decoded is List) {
        final List<String> loaded = decoded
            .whereType<String>()
            .where((String s) => s.trim().isNotEmpty)
            .toList();
        if (loaded.isNotEmpty) setState(() => _recents = loaded);
      }
    } catch (_) {
      // Keep the defaults.
    }
  }

  void _persistRecents() {
    SharedPreferences.getInstance().then((SharedPreferences prefs) {
      prefs.setString(_kRecentsKey, jsonEncode(_recents));
    }).catchError((Object _) {});
  }

  String get _radiusLabel {
    final double km = widget.radiusKm;
    final String v = km % 1 == 0 ? km.toStringAsFixed(0) : km.toStringAsFixed(1);
    return '$v km';
  }

  List<HomeOffer> get _catalogue {
    final Set<String> seen =
        widget.offers.map((HomeOffer o) => o.id).toSet();
    return <HomeOffer>[
      ...widget.offers,
      for (final HomeOffer o in _kSearchExtraOffers)
        if (!seen.contains(o.id)) o,
    ];
  }

  bool _inScope(HomeOffer o) =>
      _allKolkata || o.distanceKm <= widget.radiusKm;

  bool _offerMatches(HomeOffer o, String q) =>
      o.title.toLowerCase().contains(q) ||
      o.shopName.toLowerCase().contains(q) ||
      o.category.toLowerCase().contains(q);

  List<HomeOffer> _resultsFor(String q) {
    final List<HomeOffer> list = _catalogue
        .where((HomeOffer o) => _inScope(o) && _offerMatches(o, q))
        .toList();
    list.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return list;
  }

  List<_ShopHit> _shopsFor(String q) {
    final Map<String, _ShopHit> byName = <String, _ShopHit>{};
    for (final HomeOffer o in _catalogue) {
      if (!_inScope(o)) continue;
      final bool shopHit = o.shopName.toLowerCase().contains(q) ||
          o.category.toLowerCase().contains(q);
      if (!shopHit) continue;
      final int active = _catalogue
          .where((HomeOffer x) => x.shopName == o.shopName && _inScope(x))
          .length;
      final _ShopHit? prev = byName[o.shopName];
      if (prev == null || o.distanceKm < prev.distanceKm) {
        byName[o.shopName] = _ShopHit(
          name: o.shopName,
          category: o.category,
          distanceKm: prev != null && prev.distanceKm < o.distanceKm
              ? prev.distanceKm
              : o.distanceKm,
          activeOffers: active,
        );
      }
    }
    final List<_ShopHit> shops = byName.values.toList();
    shops.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return shops;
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

  void _remember(String raw) {
    final String term = raw.trim();
    if (term.isEmpty) return;
    setState(() {
      _recents.removeWhere((String r) => r.toLowerCase() == term.toLowerCase());
      _recents.insert(0, term);
      if (_recents.length > 8) _recents.length = 8;
    });
    _persistRecents();
  }

  void _applyQuery(String raw, {bool remember = false}) {
    if (remember) _remember(raw);
    _controller.value = TextEditingValue(
      text: raw,
      selection: TextSelection.collapsed(offset: raw.length),
    );
    setState(() => _query = raw);
  }

  void _clearQuery() {
    _controller.clear();
    setState(() => _query = '');
  }

  String _distanceLabel(double km) =>
      km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final bool searching = _query.trim().isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: _kCream,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: _kCream,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(18 * u, 6 * u, 14 * u, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    _roundBackButton(u),
                    SizedBox(width: 6 * u),
                    Expanded(child: _searchField(u)),
                  ],
                ),
              ),
              SizedBox(height: 12 * u),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 22 * u),
                child: _scopeLine(u),
              ),
              SizedBox(height: 6 * u),
              Expanded(
                child: searching ? _results(u) : _idle(u),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roundBackButton(double u) {
    return TapFeedback.sticker(
      onTap: () => Navigator.of(context).pop(),
      child: Container(
        width: 46 * u,
        height: 46 * u,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _kWhite,
          shape: BoxShape.circle,
          border: Border.all(color: _kInk, width: 1.8 * u),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _kInk,
              offset: Offset(3 * u, 3 * u),
              blurRadius: 0,
            ),
          ],
        ),
        child: Icon(Icons.arrow_back_ios_new_rounded,
            size: 18 * u, color: _kInk),
      ),
    );
  }

  Widget _searchField(double u) {
    final bool hasText = _controller.text.isNotEmpty;
    return Container(
      height: 54 * u,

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
      child: Row(
        children: <Widget>[
          SizedBox(width: 14 * u),
          Icon(Icons.search, size: 15 * u, color: _kMuted),
          SizedBox(width: 8 * u),
          Expanded(
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (String v) => setState(() => _query = v),
              onSubmitted: _remember,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 16 * u,
                color: _kInk,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                isCollapsed: true,
                hintText: 'Shops, offers, brands...',
                hintStyle: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 15 * u,
                  color: _kMuted,
                ),
              ),
            ),
          ),
          if (hasText)
            Padding(
              padding: EdgeInsets.only(right: 12 * u),
              child: TapFeedback.pill(
                onTap: _clearQuery,
                child: Container(
                  width: 26 * u,
                  height: 26 * u,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: _kClearBeige,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.close, size: 15 * u, color: _kInk),
                ),
              ),
            )
          else
            SizedBox(width: 14 * u),
        ],
      ),
    );
  }

  Widget _scopeLine(double u) {
    final TextStyle base = TextStyle(
      fontFamily: 'Inter',
      fontSize: 14 * u,
      color: _kMuted,
    );
    final TextStyle strong = TextStyle(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w800,
      fontSize: 14 * u,
      color: _kInk,
    );
    final TextStyle link = TextStyle(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w700,
      fontSize: 14 * u,
      color: _kOrange,
    );
    return Row(
      children: <Widget>[
        Icon(Icons.location_on_outlined, size: 15 * u, color: _kMuted),
        SizedBox(width: 5 * u),
        Flexible(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text('Searching ', style: base),
              if (!_allKolkata) ...<Widget>[
                Text('within ', style: base),
                Text(_radiusLabel, style: strong),
                Text(' of ${widget.locality} · ', style: base),
                TapFeedback.link(
                  onTap: () => setState(() => _allKolkata = true),
                  child: Text('Search all of Kolkata', style: link),
                ),
              ] else ...<Widget>[
                Text('all of Kolkata · ', style: base),
                TapFeedback.link(
                  onTap: () => setState(() => _allKolkata = false),
                  child: Text(
                    'Within $_radiusLabel of ${widget.locality}',
                    style: link,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  TextStyle _sectionLabel(double u) => TextStyle(
        fontFamily: 'IBMPlexMono',
        fontWeight: FontWeight.w500,
        fontSize: 12 * u,
        letterSpacing: 1.6 * u,
        color: _kMuted,
      );

  // ---------------------------------------------------------------- idle --

  Widget _idle(double u) {
    return ListView(
      padding: EdgeInsets.fromLTRB(20 * u, 16 * u, 20 * u, 24 * u),
      children: <Widget>[
        if (_recents.isNotEmpty) ...<Widget>[
          Row(
            children: <Widget>[
              Text('RECENT', style: _sectionLabel(u)),
              const Spacer(),
              TapFeedback.link(
                onTap: () {
                  setState(_recents.clear);
                  _persistRecents();
                },
                child: Text(
                  'Clear all',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 14 * u,
                    color: _kOrange,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 4 * u),
          for (int i = 0; i < _recents.length; i++) ...<Widget>[
            _recentRow(u, _recents[i]),
            if (i < _recents.length - 1)
              Divider(height: 1, thickness: 1, color: _kDivider),
          ],
          SizedBox(height: 22 * u),
        ],
        Text('POPULAR NEARBY THIS WEEK', style: _sectionLabel(u)),
        SizedBox(height: 12 * u),
        Wrap(
          spacing: 12 * u,
          runSpacing: 10 * u,
          children: <Widget>[
            for (final String term in _kPopular) _popularChip(u, term),
          ],
        ),
        SizedBox(height: 24 * u),
        Text('BROWSE CATEGORIES', style: _sectionLabel(u)),
        SizedBox(height: 12 * u),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10 * u,
          mainAxisSpacing: 10 * u,
          childAspectRatio: 4.15,
          children: <Widget>[
            for (final (String label, int count) in _kBrowseCategories)
              _categoryCard(u, label, count),
          ],
        ),
      ],
    );
  }

  Widget _recentRow(double u, String term) {
    return TapFeedback.link(
      onTap: () => _applyQuery(term, remember: true),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 15 * u),
        child: Row(
          children: <Widget>[
            Icon(Icons.history, size: 19 * u, color: _kMuted),
            SizedBox(width: 14 * u),
            Expanded(
              child: Text(
                term,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 16 * u,
                  color: _kInk,
                ),
              ),
            ),
            TapFeedback.pill(
              onTap: () {
                setState(
                  () => _recents.removeWhere(
                    (String r) => r.toLowerCase() == term.toLowerCase(),
                  ),
                );
                _persistRecents();
              },
              child: Padding(
                padding: EdgeInsets.all(4 * u),
                child: Icon(Icons.close, size: 18 * u, color: _kMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _popularChip(double u, String term) {
    return TapFeedback.sticker(
      onTap: () => _applyQuery(term, remember: true),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16 * u, vertical: 11 * u),
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(999 * u),
          border: Border.all(color: _kInk, width: 1.6 * u),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _kInk,
              offset: Offset(2 * u, 2 * u),
              blurRadius: 0,
            ),
          ],
        ),
        child: Text(
          term,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 14 * u,
            color: _kInk,
          ),
        ),
      ),
    );
  }

  Widget _categoryCard(double u, String label, int count) {
    return TapFeedback.sticker(
      onTap: () => _applyQuery(label, remember: true),
      child: Container(
        alignment: Alignment.centerLeft,
        padding: EdgeInsets.symmetric(horizontal: 16 * u),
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
        child: Row(
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 15 * u,
                color: _kInk,
              ),
            ),
            SizedBox(width: 8 * u),
            Text(
              '$count',
              style: TextStyle(
                fontFamily: 'IBMPlexMono',
                fontSize: 13 * u,
                color: _kMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- results --

  Widget _results(double u) {
    final String q = _query.trim().toLowerCase();
    final List<_ShopHit> shops = _shopsFor(q);
    final List<HomeOffer> offers = _resultsFor(q);

    if (shops.isEmpty && offers.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24 * u),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.search_off, size: 40 * u, color: _kMuted),
              SizedBox(height: 12 * u),
              Text(
                'No matches for “${_query.trim()}”',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w800,
                  fontSize: 16 * u,
                  color: _kInk,
                ),
              ),
              SizedBox(height: 6 * u),
              Text(
                _allKolkata
                    ? 'Try a different spelling, or clear the search.'
                    : 'Try “Search all of Kolkata” above, or a different spelling.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14 * u,
                  color: _kMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(16 * u, 16 * u, 16 * u, 24 * u),
      children: <Widget>[
        if (shops.isNotEmpty) ...<Widget>[
          Padding(
            padding: EdgeInsets.only(left: 4 * u),
            child: Text('SHOPS · ${shops.length}', style: _sectionLabel(u)),
          ),
          SizedBox(height: 10 * u),
          for (int i = 0; i < shops.length; i++) ...<Widget>[
            _shopCard(u, shops[i]),
            if (i < shops.length - 1) SizedBox(height: 12 * u),
          ],
          SizedBox(height: 20 * u),
        ],
        if (offers.isNotEmpty) ...<Widget>[
          Padding(
            padding: EdgeInsets.only(left: 4 * u),
            child: Text('OFFERS · ${offers.length}', style: _sectionLabel(u)),
          ),
          SizedBox(height: 10 * u),
          for (int i = 0; i < offers.length; i++) ...<Widget>[
            HomeOfferCard(
              u: u,
              offer: offers[i],
              saved: _savedIds.contains(offers[i].id),
              selected: false,
              onTap: () => Navigator.of(context).pop(offers[i].id),
              onToggleSave: () => _toggleSaved(offers[i]),
            ),
            if (i < offers.length - 1) SizedBox(height: 12 * u),
          ],
        ],
      ],
    );
  }

  Widget _shopCard(double u, _ShopHit shop) {
    final String noun = shop.activeOffers == 1 ? 'offer' : 'offers';
    return TapFeedback.sticker(
      onTap: () => _applyQuery(shop.name, remember: true),
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(18 * u),
          border: Border.all(color: _kInk, width: 1.8 * u),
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
              width: 44 * u,
              height: 44 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _kTagBeige,
                borderRadius: BorderRadius.circular(12 * u),
              ),
              child: Icon(Icons.storefront, size: 22 * u, color: _kInk),
            ),
            SizedBox(width: 12 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    shop.name,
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
                    '${shop.category} · ${_distanceLabel(shop.distanceKm)} · '
                    '${shop.activeOffers} active $noun',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 14 * u,
                      color: _kMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 22 * u, color: _kMuted),
          ],
        ),
      ),
    );
  }
}