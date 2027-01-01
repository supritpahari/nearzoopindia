import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'src/analytics.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kInk = Color(0xFF1B1A17);
const Color _kCream = Color(0xFFFFF5E1);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kDivider = Color(0xFFE3D9C4);
const Color _kClearBeige = Color(0xFFFFE3B3);

/// Full-screen search — "5 _ Search _ recent_" / "5 _ Search _ results_".
///
/// Idle state: scope line, recent searches (per-item delete + Clear all),
/// popular-nearby chips and browse-category cards. Typing switches to the
/// results state: SHOPS and OFFERS sections, filtered live over [offers],
/// honoring the radius scope unless the user taps "Search everywhere".
/// Popular terms and browse counts are derived from those same real
/// offers; recents are only the user's own stored searches.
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
    this.locality = '',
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
  bool _allAreas = false;
  late List<String> _recents;
  late final Set<String> _savedIds;

  @override
  void initState() {
    super.initState();
    // No seeded history: recents are only what this user actually
    // searched (loaded from SharedPreferences below).
    _recents = <String>[];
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

  /// Recent searches persist on-device. Keyed by uid when known so a
  /// later sign-in keeps its own history; the anonymous id is stable
  /// per install anyway.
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
        setState(() => _recents = loaded);
      }
    } catch (_) {
      // No stored history — section stays hidden.
    }
  }

  void _persistRecents() {
    SharedPreferences.getInstance()
        .then((SharedPreferences prefs) {
          prefs.setString(_kRecentsKey, jsonEncode(_recents));
        })
        .catchError((Object _) {});
  }

  String get _radiusLabel {
    final double km = widget.radiusKm;
    final String v = km % 1 == 0
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1);
    return '$v km';
  }

  /// Real offers only — nothing is injected into search results.
  List<HomeOffer> get _catalogue => widget.offers;

  /// Popular searches derived from the live catalogue: shop names of
  /// in-scope active offers, most offers first (then nearest).
  List<String> get _popularTerms {
    final Map<String, int> counts = <String, int>{};
    final Map<String, double> nearest = <String, double>{};
    for (final HomeOffer o in _catalogue) {
      if (o.expired || !_inScope(o)) continue;
      counts[o.shopName] = (counts[o.shopName] ?? 0) + 1;
      final double? prev = nearest[o.shopName];
      if (prev == null || o.distanceKm < prev) {
        nearest[o.shopName] = o.distanceKm;
      }
    }
    final List<String> terms = counts.keys.toList()
      ..sort((a, b) {
        final int byCount = counts[b]!.compareTo(counts[a]!);
        if (byCount != 0) return byCount;
        final int byDistance = nearest[a]!.compareTo(nearest[b]!);
        return byDistance != 0 ? byDistance : a.compareTo(b);
      });
    return terms.take(7).toList();
  }

  /// Browse-category counts computed from in-scope active offers.
  List<(String, int)> get _browseCategories {
    final Map<String, int> counts = <String, int>{};
    for (final HomeOffer o in _catalogue) {
      if (o.expired || !_inScope(o)) continue;
      counts[o.category] = (counts[o.category] ?? 0) + 1;
    }
    final List<MapEntry<String, int>> entries = counts.entries.toList()
      ..sort((a, b) {
        final int byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    return entries.map((e) => (e.key, e.value)).toList();
  }

  bool _inScope(HomeOffer o) => _allAreas || o.distanceKm <= widget.radiusKm;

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
      final bool shopHit =
          o.shopName.toLowerCase().contains(q) ||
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
    track('search_performed', <String, Object?>{
      'query_length': raw.trim().length,
      'scope': _allAreas ? 'all' : 'radius',
    });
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
              Expanded(child: searching ? _results(u) : _idle(u)),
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
        child: Icon(
          Icons.arrow_back_ios_new_rounded,
          size: 18 * u,
          color: _kInk,
        ),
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
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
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
              if (!_allAreas) ...<Widget>[
                Text('within ', style: base),
                Text(_radiusLabel, style: strong),
                if (widget.locality.isNotEmpty)
                  Text(' of ${widget.locality}', style: base),
                Text(' · ', style: base),
                TapFeedback.link(
                  onTap: () => setState(() => _allAreas = true),
                  child: Text('Search everywhere', style: link),
                ),
              ] else ...<Widget>[
                Text('all areas · ', style: base),
                TapFeedback.link(
                  onTap: () => setState(() => _allAreas = false),
                  child: Text(
                    'Within $_radiusLabel${widget.locality.isEmpty ? '' : ' of ${widget.locality}'}',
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
        if (_popularTerms.isNotEmpty) ...<Widget>[
          Text('POPULAR NEARBY THIS WEEK', style: _sectionLabel(u)),
          SizedBox(height: 12 * u),
          Wrap(
            spacing: 12 * u,
            runSpacing: 10 * u,
            children: <Widget>[
              for (final String term in _popularTerms) _popularChip(u, term),
            ],
          ),
          SizedBox(height: 24 * u),
        ],
        if (_browseCategories.isNotEmpty) ...<Widget>[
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
              for (final (String label, int count) in _browseCategories)
                _categoryCard(u, label, count),
            ],
          ),
        ],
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

  /// Closest real term (category or shop name from the catalogue) to
  /// the query by edit distance, within a forgiving threshold — or
  /// null when nothing is genuinely close.
  String? get _suggestion {
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return null;
    final Set<String> candidates = <String>{
      for (final HomeOffer o in _catalogue)
        if (!o.expired) ...<String>[o.category, o.shopName],
    };
    String? best;
    int bestDistance = 1 << 30;
    for (final String c in candidates) {
      final int d = _levenshtein(q, c.toLowerCase());
      if (d < bestDistance) {
        bestDistance = d;
        best = c;
      }
    }
    final int threshold = (q.length ~/ 3) + 2;
    return bestDistance <= threshold ? best : null;
  }

  /// Designed no-results state: tilted yellow "?" tile, Nothing-for
  /// heading, scope-aware body, optional did-you-mean, widen-search
  /// CTA, and Browse categories back to the idle state.
  Widget _noResults(double u) {
    final String query = _query.trim();
    final String body = _allAreas
        ? 'No active offers or shops matched anywhere.'
        : widget.locality.isNotEmpty
        ? 'No active offers or shops matched within '
              '$_radiusLabel of ${widget.locality}.'
        : 'No active offers or shops matched within $_radiusLabel.';
    final String? suggestion = _suggestion;
    return ListView(
      padding: EdgeInsets.fromLTRB(20 * u, 24 * u, 20 * u, 24 * u),
      children: <Widget>[
        Align(
          alignment: Alignment.centerLeft,
          child: Transform.rotate(
            angle: -0.06,
            child: Container(
              width: 112 * u,
              height: 112 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFFC631),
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
                '?',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 48 * u,
                  color: _kInk,
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: 22 * u),
        Text(
          'Nothing for “$query”.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 30 * u,
            height: 1.12,
            letterSpacing: -0.5 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 10 * u),
        Text(
          body,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w400,
            fontSize: 15 * u,
            height: 1.4,
            color: _kMuted,
          ),
        ),
        if (suggestion != null) ...<Widget>[
          SizedBox(height: 16 * u),
          Row(
            children: <Widget>[
              Text(
                'Did you mean ',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                  fontSize: 15 * u,
                  color: _kMuted,
                ),
              ),
              TapFeedback.link(
                animate: false,
                onTap: () => _applyQuery(suggestion, remember: true),
                child: Text(
                  suggestion,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 15 * u,
                    color: _kInk,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              Text(
                '?',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                  fontSize: 15 * u,
                  color: _kMuted,
                ),
              ),
            ],
          ),
        ],
        if (!_allAreas) ...<Widget>[
          SizedBox(height: 18 * u),
          SignInCta(
            label: 'Search everywhere',
            onTap: () => setState(() => _allAreas = true),
            filled: false,
            icon: Icons.language,
            width: double.infinity,
            height: 54 * u,
            fontSize: 16 * u,
          ),
        ],
        SizedBox(height: 18 * u),
        Center(
          child: TapFeedback.link(
            onTap: _clearQuery,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.grid_view, size: 18 * u, color: _kInk),
                SizedBox(width: 8 * u),
                Text(
                  'Browse categories',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 15 * u,
                    color: _kInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _results(double u) {
    final String q = _query.trim().toLowerCase();
    final List<_ShopHit> shops = _shopsFor(q);
    final List<HomeOffer> offers = _resultsFor(q);

    if (shops.isEmpty && offers.isEmpty) {
      return _noResults(u);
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

/// Classic Levenshtein edit distance (insert/delete/substitute),
/// used for the no-results "Did you mean" suggestion.
int _levenshtein(String a, String b) {
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  List<int> prev = List<int>.generate(b.length + 1, (int j) => j);
  List<int> curr = List<int>.filled(b.length + 1, 0);
  for (int i = 1; i <= a.length; i++) {
    curr[0] = i;
    for (int j = 1; j <= b.length; j++) {
      final int cost = a[i - 1] == b[j - 1] ? 0 : 1;
      int best = prev[j] + 1; // delete
      final int insert = curr[j - 1] + 1;
      if (insert < best) best = insert;
      final int substitute = prev[j - 1] + cost;
      if (substitute < best) best = substitute;
      curr[j] = best;
    }
    final List<int> tmp = prev;
    prev = curr;
    curr = tmp;
  }
  return prev[b.length];
}
