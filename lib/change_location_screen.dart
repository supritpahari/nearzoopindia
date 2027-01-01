import 'src/analytics.dart';

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'location_service.dart';
import 'pin_drop_screen.dart';
import 'src/locality_search.dart';
import 'widgets/locality_sheet.dart';
import 'widgets/radius_slider.dart';
import 'widgets/tap_feedback.dart';

/// What a confirmed location change hands back to the home screen.
class ChangeLocationResult {
  const ChangeLocationResult({
    required this.fix,
    required this.place,
    required this.radiusKm,
  });

  final LatLng fix;
  final String place;
  final double radiusKm;
}

class _RecentPlace {
  const _RecentPlace({
    required this.name,
    required this.subtitle,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String subtitle;
  final double lat;
  final double lng;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'subtitle': subtitle,
    'lat': lat,
    'lng': lng,
  };

  factory _RecentPlace.fromJson(Map<String, dynamic> json) => _RecentPlace(
    name: json['name'] as String,
    subtitle: json['subtitle'] as String,
    lat: (json['lat'] as num).toDouble(),
    lng: (json['lng'] as num).toDouble(),
  );
}

/// Change-location screen (design "13 _ Change location"): search field,
/// use-current-location and drop-a-pin rows, recently used places, the
/// Across West Bengal city rail and the search-radius card.
///
/// Popping back returns a [ChangeLocationResult] (or null when nothing
/// changed), which the home screen applies to its fix/locality/radius.
class ChangeLocationScreen extends StatefulWidget {
  const ChangeLocationScreen({
    super.key,
    this.initialFix,
    this.initialLocality = '',
    this.initialRadiusKm = 2.0,
    this.localitySearcher,
    this.locationResolver,
    this.useRealMap = true,
  });

  final LatLng? initialFix;
  final String initialLocality;
  final double initialRadiusKm;
  final LocalitySearcher? localitySearcher;
  final Future<LocationResult> Function()? locationResolver;
  final bool useRealMap;

  @override
  State<ChangeLocationScreen> createState() => _ChangeLocationScreenState();
}

class _ChangeLocationScreenState extends State<ChangeLocationScreen> {
  static const Color kCream = Color(0xFFFFF4E0);
  static const Color kWhite = Color(0xFFFFFFFF);
  static const Color kInk = Color(0xFF1B1A17);
  static const Color kMuted = Color(0xFF6A6152);
  static const Color kTileBeige = Color(0xFFFFEFD2);
  static const Color kGpsGreen = Color(0xFF1E9E5A);

  static const double _minKm = 0.5;
  static const double _maxKm = 10.0;
  static const double _stepKm = 0.5;
  static const String _prefsKey = 'nz.recent_localities';

  static const List<String> _cities = <String>[
    'Kolkata',
    'Howrah',
    'Siliguri',
    'Durgapur',
    'Asansol',
    'Bardhaman',
    'Kharagpur',
    'Darjeeling',
  ];

  late double _radiusKm;
  LatLng? _fix;
  String _place = '';
  bool _busy = false;
  bool _showSearch = false;

  /// The user's own previously picked places, loaded from
  /// SharedPreferences. Starts empty — no dummy/sample recents:
  /// the section only appears once the user has actually picked
  /// somewhere (see [_applyChoice], which persists every pick).
  List<_RecentPlace> _recents = <_RecentPlace>[];

  @override
  void initState() {
    super.initState();
    trackScreen('change_location');
    _radiusKm = widget.initialRadiusKm;
    _fix = widget.initialFix;
    // Never show raw coordinates as the place name (older builds could
    // pass them in as the locality): treat them as unknown.
    _place = _looksLikeCoordinates(widget.initialLocality)
        ? ''
        : widget.initialLocality;
    _loadRecents();
  }

  String get _radiusLabel =>
      '${(_radiusKm % 1 == 0 ? _radiusKm.toStringAsFixed(0) : _radiusKm.toStringAsFixed(1))} km';

  Future<void> _loadRecents() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
        setState(
          () => _recents = decoded
              .map(
                (dynamic e) => _RecentPlace.fromJson(e as Map<String, dynamic>),
              )
              .toList(),
        );
        return;
      }
    } catch (_) {
      // No stored recents (new user, or no plugin in tests) — the
      // Recently Used section simply stays hidden.
    }
  }

  static bool _looksLikeCoordinates(String value) {
    return RegExp(r'^-?\d{1,3}\.\d+\s*,\s*-?\d{1,3}\.\d+$')
        .hasMatch(value.trim());
  }

  Future<void> _saveRecents() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode(_recents.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  void _applyChoice(
    LatLng fix,
    String place, {
    bool asRecent = true,
    String? subtitle,
  }) {
    if (asRecent) {
      setState(() {
        _recents = <_RecentPlace>[
          _RecentPlace(
            name: place,
            // Real context for the pick (search hit's full address,
            // pin area, …); generic picks stay generic instead of
            // repeating the place name back at itself.
            subtitle:
                subtitle ??
                (place == 'Pinned spot'
                    ? 'Dropped pin'
                    : 'Chosen manually · $place'),
            lat: fix.latitude,
            lng: fix.longitude,
          ),
          ..._recents.where((e) => e.name != place),
        ].take(5).toList();
      });
      _saveRecents();
    }
    Navigator.of(context)
        .pop(ChangeLocationResult(fix: fix, place: place, radiusKm: _radiusKm));
  }

  Future<void> _useCurrentLocation() async {
    if (_busy) return;
    setState(() => _busy = true);
    LocationResult result;
    try {
      result = await (widget.locationResolver ?? resolveCurrentLocation)();
    } catch (_) {
      result = const LocationResult(LocationStatus.failed, null);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.status == LocationStatus.found &&
        result.lat != null &&
        result.lng != null) {
      _applyChoice(
        LatLng(result.lat!, result.lng!),
        (result.place ?? '').trim().isEmpty
            ? 'Current location'
            : result.place!.trim(),
        asRecent: false,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't get your current location. Try a search or drop a pin.",
          ),
          backgroundColor: kInk,
        ),
      );
    }
  }

  Future<void> _pickCity(String city) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final List<LocalityHit> hits =
          await (widget.localitySearcher ?? searchLocalities)(city);
      if (!mounted) return;
      if (hits.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('No match for $city.')));
        return;
      }
      final LocalityHit hit = hits.first;
      _applyChoice(
        LatLng(hit.lat, hit.lng),
        hit.primary,
        subtitle: hit.secondary.isNotEmpty
            ? hit.secondary
            : 'Chosen manually · ${hit.primary}',
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Search failed — check your connection.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPinDrop() async {
    final PinDropResult? picked = await Navigator.of(context)
        .push<PinDropResult>(
          MaterialPageRoute<PinDropResult>(
            builder: (_) => PinDropScreen(
              initialFix: _fix ?? const LatLng(22.5186, 88.3655),
              radiusKm: _radiusKm,
              useRealMap: widget.useRealMap,
            ),
          ),
        );
    if (picked != null && mounted) {
      _applyChoice(picked.fix, picked.place);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.sizeOf(context);
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final double u = size.width / 396;
    return Scaffold(
      backgroundColor: kCream,
      body: Stack(
        children: <Widget>[
          ListView(
            padding: EdgeInsets.fromLTRB(
              14 * u,
              insets.top + 10 * u,
              14 * u,
              insets.bottom + 24 * u,
            ),
            children: <Widget>[
              // Header
              Row(
                children: <Widget>[
                  TapFeedback.pill(
                    onTap: () => Navigator.of(context).pop(
                      _fix == null
                          ? null
                          : ChangeLocationResult(
                              fix: _fix!,
                              place: _place,
                              radiusKm: _radiusKm,
                            ),
                    ),
                    child: Container(
                      width: 48 * u,
                      height: 48 * u,
                      decoration: BoxDecoration(
                        color: kWhite,
                        shape: BoxShape.circle,
                        border: Border.all(color: kInk, width: 1.8 * u),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: kInk,
                            offset: Offset(2.5 * u, 2.5 * u),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.arrow_back_ios_new,
                        size: 18 * u,
                        color: kInk,
                      ),
                    ),
                  ),
                  SizedBox(width: 14 * u),
                  Text(
                    'Change location',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w900,
                      fontSize: 26 * u,
                      letterSpacing: -0.5 * u,
                      color: kInk,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 18 * u),
              // Search field (opens the Nominatim bottom sheet)
              TapFeedback.sticker(
                onTap: () => setState(() => _showSearch = true),
                child: Container(
                  height: 56 * u,
                  padding: EdgeInsets.symmetric(horizontal: 16 * u),
                  decoration: _cardDecoration(u),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.search, size: 20 * u, color: kMuted),
                      SizedBox(width: 12 * u),
                      Text(
                        'Town, locality or landmark',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w500,
                          fontSize: 16 * u,
                          color: kMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 16 * u),
              // Use current / drop a pin
              Container(
                decoration: _cardDecoration(u),
                child: Column(
                  children: <Widget>[
                    _actionRow(
                      u,
                      icon: Icons.my_location,
                      title: 'Use my current location',
                      subtitle: _busy
                          ? 'Finding your location…'
                          : _place.isNotEmpty
                          ? 'Device location · $_place'
                          : 'Device location',
                      trailing: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10 * u,
                          vertical: 4 * u,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDFF3E6),
                          borderRadius: BorderRadius.circular(10 * u),
                        ),
                        child: Text(
                          'GPS',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 11 * u,
                            color: kGpsGreen,
                          ),
                        ),
                      ),
                      onTap: _useCurrentLocation,
                    ),
                    Divider(height: 1, color: const Color(0xFFE7DCC2)),
                    _actionRow(
                      u,
                      icon: Icons.map_outlined,
                      title: 'Drop a pin on the map',
                      subtitle: 'Move the map to set an exact spot',
                      trailing: Icon(
                        Icons.chevron_right,
                        size: 20 * u,
                        color: kMuted,
                      ),
                      onTap: _openPinDrop,
                    ),
                  ],
                ),
              ),
              if (_recents.isNotEmpty) ...<Widget>[
                SizedBox(height: 22 * u),
                _sectionLabel(u, 'RECENTLY USED'),
                SizedBox(height: 10 * u),
                Container(
                  decoration: _cardDecoration(u),
                  child: Column(
                    children: <Widget>[
                      for (int i = 0; i < _recents.length; i++) ...<Widget>[
                        if (i > 0)
                          const Divider(height: 1, color: Color(0xFFE7DCC2)),
                        _actionRow(
                          u,
                          icon: Icons.history,
                          title: _recents[i].name,
                          subtitle: _recents[i].subtitle,
                          trailing: Icon(
                            Icons.chevron_right,
                            size: 20 * u,
                            color: kMuted,
                          ),
                          onTap: () => _applyChoice(
                            LatLng(_recents[i].lat, _recents[i].lng),
                            _recents[i].name,
                            asRecent: false,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              SizedBox(height: 22 * u),
              _sectionLabel(u, 'ACROSS WEST BENGAL'),
              SizedBox(height: 10 * u),
              Wrap(
                spacing: 8 * u,
                runSpacing: 8 * u,
                children: <Widget>[
                  for (final String city in _cities)
                    TapFeedback.pill(
                      onTap: () => _pickCity(city),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16 * u,
                          vertical: 10 * u,
                        ),
                        decoration: BoxDecoration(
                          color: kWhite,
                          borderRadius: BorderRadius.circular(20 * u),
                          border: Border.all(color: kInk, width: 1.8 * u),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: kInk,
                              offset: Offset(2 * u, 2 * u),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Text(
                          city,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                            fontSize: 14 * u,
                            color: kInk,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: 22 * u),
              Container(
                decoration: _cardDecoration(u),
                padding: EdgeInsets.fromLTRB(16 * u, 14 * u, 16 * u, 18 * u),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'Search radius',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                            fontSize: 16 * u,
                            color: kInk,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _radiusLabel,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w900,
                            fontSize: 28 * u,
                            letterSpacing: -0.5 * u,
                            color: kInk,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 14 * u),
                    SizedBox(
                      height: 32 * u,
                      child: RadiusSlider(
                        progress: (_radiusKm - _minKm) / (_maxKm - _minKm),
                        onChanged: (double p) {
                          final double raw = _minKm + p * (_maxKm - _minKm);
                          final double snapped =
                              ((raw / _stepKm).round() * _stepKm).clamp(
                                _minKm,
                                _maxKm,
                              );
                          if (snapped != _radiusKm) {
                            setState(() => _radiusKm = snapped);
                          }
                        },
                      ),
                    ),
                    SizedBox(height: 8 * u),
                    // Inset by the thumb radius (slider height 32u ->
                    // inset ~15u) so labels sit under the thumb ends.
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 15 * u),
                      child: Row(
                        children: <Widget>[
                          Text(
                            '0.5 KM',
                            style: TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontWeight: FontWeight.w500,
                              fontSize: 11 * u,
                              color: kMuted,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '10 KM',
                            style: TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontWeight: FontWeight.w500,
                              fontSize: 11 * u,
                              color: kMuted,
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
          if (_showSearch)
            LocalitySheet(
              // Same design-pixel scaler the location screen uses
              // (1188-wide canvas), so the sheet matches its sizing.
              u: (double v) => v * size.width / 1188,
              searcher: widget.localitySearcher ?? searchLocalities,
              onSelect: (LocalityHit hit) {
                setState(() => _showSearch = false);
                _applyChoice(
                  LatLng(hit.lat, hit.lng),
                  hit.primary,
                  subtitle: hit.secondary.isNotEmpty
                      ? hit.secondary
                      : 'Chosen manually · ${hit.primary}',
                );
              },
              onClose: () => setState(() => _showSearch = false),
            ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration(double u) {
    return BoxDecoration(
      color: kWhite,
      borderRadius: BorderRadius.circular(16 * u),
      border: Border.all(color: kInk, width: 1.8 * u),
      boxShadow: <BoxShadow>[
        BoxShadow(color: kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
      ],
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
        color: kMuted,
      ),
    );
  }

  Widget _actionRow(
    double u, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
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
                color: kTileBeige,
                borderRadius: BorderRadius.circular(14 * u),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22 * u, color: kInk),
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
                      color: kInk,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w400,
                      fontSize: 13.5 * u,
                      height: 1.3,
                      color: kMuted,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 10 * u),
            trailing,
          ],
        ),
      ),
    );
  }
}
