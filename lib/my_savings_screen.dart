import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'sign_in_screen.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kGreen = Color(0xFF1E9E5A);
const Color _kRed = Color(0xFFD92D20);

/// My savings (design): verified savings from shop-confirmed
/// redemptions with a stated rupee value, plus an estimated figure
/// for unstated ones (parsed from the offer's discount label —
/// never from viewing/saving/claiming alone).
class MySavingsScreen extends StatefulWidget {
  const MySavingsScreen({
    super.key,
    this.initialRedemptions,
    this.dataService,
    this.signedInPhone,
    this.year,
  });

  final List<RedemptionRecord>? initialRedemptions;
  final NearZoopDataService? dataService;
  final String? signedInPhone;
  final int? year;

  @override
  State<MySavingsScreen> createState() => _MySavingsScreenState();
}

class _MySavingsScreenState extends State<MySavingsScreen> {
  List<RedemptionRecord> _items = <RedemptionRecord>[];
  StreamSubscription<List<RedemptionRecord>>? _sub;
  bool _loaded = false;

  int get _year => widget.year ?? DateTime.now().year;

  @override
  void initState() {
    super.initState();
    trackScreen('my_savings');
    if (widget.initialRedemptions != null) {
      _items = List<RedemptionRecord>.from(widget.initialRedemptions!);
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
    if (service == null) {
      _loaded = true;
      return;
    }
    _sub = service.watchMyRedemptions().listen(
      (List<RedemptionRecord> list) {
        if (!mounted) return;
        setState(() {
          _items = list;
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

  String _inr(int v) =>
      '₹${v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (Match m) => '${m[1]},')}';

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);

    int verified = 0;
    int verifiedCount = 0;
    int estimated = 0;
    int unstatedCount = 0;
    for (final RedemptionRecord r in _items) {
      if (r.at != null && r.at!.year != _year) continue;
      final int? stated = parseRupeeAmount(r.value);
      if (stated != null) {
        verified += stated;
        verifiedCount++;
      } else {
        unstatedCount++;
        estimated += parseRupeeAmount(r.discountLabel) ?? 0;
      }
    }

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
                'My savings',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 24 * u,
                  letterSpacing: -0.5 * u,
                  color: _kInk,
                ),
              ),
            ],
          ),
          SizedBox(height: 20 * u),
          Container(
            padding: EdgeInsets.all(20 * u),
            decoration: BoxDecoration(
              color: _kGreen,
              borderRadius: BorderRadius.circular(22 * u),
              border: Border.all(color: _kInk, width: 2.2 * u),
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
                Text(
                  'VERIFIED SAVINGS  ·  $_year',
                  style: TextStyle(
                    fontFamily: 'IBMPlexMono',
                    fontWeight: FontWeight.w500,
                    fontSize: 12.5 * u,
                    letterSpacing: 1.6 * u,
                    color: _kWhite.withValues(alpha: 0.85),
                  ),
                ),
                SizedBox(height: 10 * u),
                Text(
                  _loaded ? _inr(verified) : '—',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 52 * u,
                    letterSpacing: -1 * u,
                    color: _kWhite,
                  ),
                ),
                SizedBox(height: 8 * u),
                Text(
                  verifiedCount == 1
                      ? 'From 1 redemption confirmed by a shop with a stated value.'
                      : 'From $verifiedCount redemptions confirmed by shops with a stated value.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                    fontSize: 15 * u,
                    height: 1.4,
                    color: _kWhite.withValues(alpha: 0.92),
                  ),
                ),
              ],
            ),
          ),
          if (unstatedCount > 0) ...<Widget>[
            SizedBox(height: 16 * u),
            Container(
              padding: EdgeInsets.all(18 * u),
              decoration: BoxDecoration(
                color: _kWhite,
                borderRadius: BorderRadius.circular(20 * u),
                border: Border.all(color: _kInk, width: 2.2 * u),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'ESTIMATED (NOT VERIFIED)',
                          style: TextStyle(
                            fontFamily: 'IBMPlexMono',
                            fontWeight: FontWeight.w500,
                            fontSize: 12 * u,
                            letterSpacing: 1.4 * u,
                            height: 1.5,
                            color: _kMuted,
                          ),
                        ),
                        SizedBox(height: 6 * u),
                        Text(
                          estimated > 0 ? '~${_inr(estimated)}' : '~₹0',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w900,
                            fontSize: 30 * u,
                            color: _kMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 14 * u),
                  Expanded(
                    child: Text(
                      '$unstatedCount redemption${unstatedCount == 1 ? '' : 's'} where the shop didn’t state a value. Our estimate.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w400,
                        fontSize: 14.5 * u,
                        height: 1.4,
                        color: _kMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: 24 * u),
          Text(
            'HOW WE COUNT',
            style: TextStyle(
              fontFamily: 'IBMPlexMono',
              fontWeight: FontWeight.w500,
              fontSize: 12 * u,
              letterSpacing: 1.6 * u,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 14 * u),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.check, size: 20 * u, color: _kGreen),
              SizedBox(width: 12 * u),
              Expanded(
                child: Text(
                  'Counted: redemptions a shop scanned or confirmed, using the value they stated or the bill discount.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                    fontSize: 15 * u,
                    height: 1.45,
                    color: _kInk,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 14 * u),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.close, size: 20 * u, color: _kRed),
              SizedBox(width: 12 * u),
              Expanded(
                child: Text(
                  'Not counted: offers you viewed, saved or claimed but didn’t redeem.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                    fontSize: 15 * u,
                    height: 1.45,
                    color: _kInk,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
