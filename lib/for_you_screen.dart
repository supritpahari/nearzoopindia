import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'sign_in_screen.dart';
import 'src/interests_store.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kGreen = Color(0xFF1E9E5A);
const Color _kSwitchOff = Color(0xFFFFE3B3);

/// All interest categories the design offers (the six home rails
/// plus Books & Stationery).
const List<String> kInterestCategories = <String>[
  'Food',
  'Mishti',
  'Fashion',
  'Groceries',
  'Electronics',
  'Beauty',
  'Services',
  'Books & Stationery',
];

/// For you (design): personalised picks from chosen interests plus
/// the categories of saved offers. The toggle + chips persist
/// on-device; turning personalisation off shows everyone's order.
class ForYouScreen extends StatefulWidget {
  const ForYouScreen({
    super.key,
    required this.offers,
    required this.savedIds,
    required this.radiusKm,
    this.onToggleSave,
    this.onOpenOffer,
    this.initialInterests,
    this.initialPersonalised,
  });

  final List<HomeOffer> offers;
  final Set<String> savedIds;
  final double radiusKm;
  final ValueChanged<HomeOffer>? onToggleSave;
  final ValueChanged<HomeOffer>? onOpenOffer;
  final Set<String>? initialInterests;
  final bool? initialPersonalised;

  @override
  State<ForYouScreen> createState() => _ForYouScreenState();
}

class _ForYouScreenState extends State<ForYouScreen> {
  Set<String> _interests = <String>{};
  bool _personalised = true;
  late final Set<String> _savedIds = Set<String>.from(widget.savedIds);

  @override
  void initState() {
    super.initState();
    trackScreen('for_you');
    if (widget.initialInterests != null) {
      _interests = Set<String>.from(widget.initialInterests!);
    } else {
      unawaited(_load());
    }
    if (widget.initialPersonalised != null) {
      _personalised = widget.initialPersonalised!;
    }
  }

  Future<void> _load() async {
    final Set<String> interests = await loadInterests();
    final bool personalised = await loadPersonalisedPicks();
    if (!mounted) return;
    setState(() {
      _interests = interests;
      if (widget.initialPersonalised == null) {
        _personalised = personalised;
      }
    });
  }

  /// Explicit interests plus categories derived from saved offers.
  Set<String> get _effective {
    final Set<String> eff = Set<String>.from(_interests);
    for (final HomeOffer o in widget.offers) {
      if (_savedIds.contains(o.id)) eff.add(o.category);
    }
    return eff;
  }

  List<HomeOffer> get _picks {
    final List<HomeOffer> inRadius = widget.offers
        .where((HomeOffer o) => !o.expired && o.distanceKm <= widget.radiusKm)
        .toList();
    if (!_personalised) {
      return inRadius..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    }
    final Set<String> eff = _effective;
    final List<HomeOffer> filtered = eff.isEmpty
        ? inRadius
        : inRadius.where((HomeOffer o) => eff.contains(o.category)).toList();
    filtered.sort((HomeOffer a, HomeOffer b) {
      final int savedCmp = (_savedIds.contains(b.id) ? 1 : 0).compareTo(
        _savedIds.contains(a.id) ? 1 : 0,
      );
      return savedCmp != 0 ? savedCmp : a.distanceKm.compareTo(b.distanceKm);
    });
    return filtered;
  }

  void _toggleInterest(String category) {
    setState(() {
      if (_interests.contains(category)) {
        _interests.remove(category);
      } else {
        _interests.add(category);
      }
    });
    unawaited(saveInterests(_interests));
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

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final Set<String> eff = _effective;
    final List<HomeOffer> picks = _picks;
    final String picksLabel = !_personalised
        ? 'THE SAME ORDER FOR EVERYONE'
        : eff.isEmpty
        ? 'NEARBY PICKS'
        : 'BECAUSE YOU LIKE ${eff.take(2).join(' & ').toUpperCase()}';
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
              Text(
                'For you',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 26 * u,
                  letterSpacing: -0.5 * u,
                  color: _kInk,
                ),
              ),
            ],
          ),
          SizedBox(height: 8 * u),
          Text(
            'Picks based only on interests you choose and offers you’ve saved.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 14.5 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 18 * u),
          Container(
            padding: EdgeInsets.all(16 * u),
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
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Personalised picks',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 17 * u,
                          color: _kInk,
                        ),
                      ),
                      SizedBox(height: 2 * u),
                      Text(
                        'Off = everyone nearby sees the same order',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w400,
                          fontSize: 13.5 * u,
                          color: _kMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 12 * u),
                GestureDetector(
                  key: const ValueKey<String>('foryou-personalised-switch'),
                  onTap: () {
                    setState(() => _personalised = !_personalised);
                    unawaited(savePersonalisedPicks(_personalised));
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 58 * u,
                    height: 34 * u,
                    decoration: BoxDecoration(
                      color: _personalised ? _kGreen : _kSwitchOff,
                      borderRadius: BorderRadius.circular(999 * u),
                      border: Border.all(color: _kInk, width: 2 * u),
                    ),
                    child: Stack(
                      children: <Widget>[
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 160),
                          top: 2.5 * u,
                          bottom: 2.5 * u,
                          left: _personalised ? 32 * u : 3 * u,
                          child: Container(
                            width: 23 * u,
                            decoration: BoxDecoration(
                              color: _kWhite,
                              shape: BoxShape.circle,
                              border: Border.all(color: _kInk, width: 1.8 * u),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 22 * u),
          _sectionLabel(u, 'YOUR INTERESTS'),
          SizedBox(height: 12 * u),
          Wrap(
            spacing: 9 * u,
            runSpacing: 10 * u,
            children: <Widget>[
              for (final String c in kInterestCategories) _interestChip(u, c),
            ],
          ),
          SizedBox(height: 24 * u),
          _sectionLabel(u, picksLabel),
          SizedBox(height: 12 * u),
          if (picks.isEmpty)
            Text(
              'No picks match yet — widen your radius or add an interest.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 14.5 * u,
                height: 1.4,
                color: _kMuted,
              ),
            )
          else
            for (int i = 0; i < picks.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: 12 * u),
              HomeOfferCard(
                u: u,
                offer: picks[i],
                saved: _savedIds.contains(picks[i].id),
                selected: false,
                onTap: () => widget.onOpenOffer?.call(picks[i]),
                onToggleSave: () => _toggleSaved(picks[i]),
              ),
            ],
        ],
      ),
    );
  }

  Widget _interestChip(double u, String category) {
    final bool selected = _interests.contains(category);
    return TapFeedback.sticker(
      onTap: () => _toggleInterest(category),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16 * u, vertical: 11 * u),
        decoration: BoxDecoration(
          color: selected ? _kInk : _kWhite,
          borderRadius: BorderRadius.circular(999 * u),
          border: Border.all(color: _kInk, width: 1.8 * u),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              selected ? Icons.check : Icons.add,
              size: 16 * u,
              color: selected ? _kWhite : _kInk,
            ),
            SizedBox(width: 6 * u),
            Text(
              category,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 15 * u,
                color: selected ? _kWhite : _kInk,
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
