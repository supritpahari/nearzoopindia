import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kGreen = Color(0xFF1E9E5A);
const Color _kGreenBg = Color(0xFFDFF3E6);
const Color _kDivider = Color(0xFFE7DCC2);

/// Redemption history (design): only shop-confirmed redemptions
/// from the `redemptions` collection. "Report a missing redemption"
/// files a `redemption_reports` doc for the shop to resolve.
class RedemptionHistoryScreen extends StatefulWidget {
  const RedemptionHistoryScreen({
    super.key,
    this.initialRedemptions,
    this.dataService,
    this.signedInPhone,
  });

  final List<RedemptionRecord>? initialRedemptions;
  final NearZoopDataService? dataService;
  final String? signedInPhone;

  @override
  State<RedemptionHistoryScreen> createState() =>
      _RedemptionHistoryScreenState();
}

class _RedemptionHistoryScreenState extends State<RedemptionHistoryScreen> {
  List<RedemptionRecord> _items = <RedemptionRecord>[];
  StreamSubscription<List<RedemptionRecord>>? _sub;
  bool _loaded = false;

  bool get _signedIn =>
      (widget.signedInPhone ?? '').isNotEmpty ||
      widget.initialRedemptions != null;

  @override
  void initState() {
    super.initState();
    trackScreen('redemption_history');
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
    if (service == null || !_signedIn) {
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

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  String _dateLabel(DateTime? at) {
    if (at == null) return '';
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
    return '${at.day} ${months[at.month - 1]} ${at.year}';
  }

  String _valueLine(RedemptionRecord r) {
    final String? value = r.value;
    if (value == null || value.isEmpty) return 'Value not stated';
    final String note = r.note ?? '';
    String base = value;
    if (!base.contains('off') &&
        parseRupeeAmount(base) != null &&
        !base.startsWith('₹')) {
      base = '₹$base';
    }
    return note.isNotEmpty ? '$base · $note' : '$base · stated by shop';
  }

  Future<void> _reportMissing() async {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final TextEditingController shop = TextEditingController();
    final TextEditingController offer = TextEditingController();
    final TextEditingController note = TextEditingController();
    final bool? go = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: _kCream,
      showDragHandle: true,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24 * u)),
      ),
      builder: (BuildContext sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          20 * u,
          6 * u,
          20 * u,
          MediaQuery.viewInsetsOf(context).bottom +
              MediaQuery.paddingOf(context).bottom +
              18 * u,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Report a missing redemption',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w900,
                fontSize: 21 * u,
                color: _kInk,
              ),
            ),
            SizedBox(height: 6 * u),
            Text(
              'The shop will see this and can confirm it. Tell us where you redeemed.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 14 * u,
                height: 1.4,
                color: _kMuted,
              ),
            ),
            SizedBox(height: 14 * u),
            _field(u, shop, 'Shop name'),
            SizedBox(height: 10 * u),
            _field(u, offer, 'Offer (e.g. 10 rosogolla for the price of 8)'),
            SizedBox(height: 10 * u),
            _field(u, note, 'Anything else? (optional)', minLines: 3),
            SizedBox(height: 16 * u),
            SignInCta(
              label: 'Send report',
              icon: Icons.flag_outlined,
              width: double.infinity,
              height: 54 * u,
              fontSize: 16 * u,
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    if (shop.text.trim().isEmpty || offer.text.trim().isEmpty) {
      _snack('Add the shop and offer so they can find it.');
      return;
    }
    try {
      NearZoopDataService service = widget.dataService ?? NearZoopDataService();
      await service.reportMissingRedemption(
        shopUid: '',
        shopName: shop.text.trim(),
        offerTitle: offer.text.trim(),
        note: note.text.trim(),
      );
      if (!mounted) return;
      _snack('Sent. The shop can confirm it from their side.');
    } catch (_) {
      if (!mounted) return;
      _snack('Couldn’t send that. Try again.');
    }
  }

  Widget _field(
    double u,
    TextEditingController c,
    String hint, {
    int minLines = 1,
  }) {
    return TextField(
      controller: c,
      minLines: minLines,
      maxLines: 4,
      style: TextStyle(fontFamily: 'Inter', fontSize: 15 * u, color: _kInk),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14.5 * u,
          color: _kMuted,
        ),
        filled: true,
        fillColor: _kWhite,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14 * u),
          borderSide: BorderSide(color: _kInk, width: 1.8 * u),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14 * u),
          borderSide: BorderSide(color: _kInk, width: 1.8 * u),
        ),
        contentPadding: EdgeInsets.all(13 * u),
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
                      'Redemption history',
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
                      'Only redemptions confirmed by the shop',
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
          if (!_loaded)
            const SizedBox.shrink()
          else if (_items.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 40 * u),
              child: Column(
                children: <Widget>[
                  Icon(Icons.history, size: 44 * u, color: _kMuted),
                  SizedBox(height: 14 * u),
                  Text(
                    'No redemptions yet.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w900,
                      fontSize: 20 * u,
                      color: _kInk,
                    ),
                  ),
                  SizedBox(height: 8 * u),
                  Text(
                    'When a shop scans your coupon, the confirmed redemption shows up here.',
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
            )
          else ...<Widget>[
            Container(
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
              child: Column(
                children: <Widget>[
                  for (int i = 0; i < _items.length; i++) ...<Widget>[
                    if (i > 0)
                      const Divider(height: 1, thickness: 1, color: _kDivider),
                    Padding(
                      padding: EdgeInsets.all(16 * u),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 48 * u,
                            height: 48 * u,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _kGreenBg,
                              borderRadius: BorderRadius.circular(14 * u),
                            ),
                            child: Icon(
                              Icons.check,
                              size: 22 * u,
                              color: _kGreen,
                            ),
                          ),
                          SizedBox(width: 14 * u),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  _items[i].offerTitle,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16 * u,
                                    height: 1.25,
                                    color: _kInk,
                                  ),
                                ),
                                SizedBox(height: 2 * u),
                                Text(
                                  '${_items[i].shopName} · ${_dateLabel(_items[i].at)}',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontWeight: FontWeight.w500,
                                    fontSize: 13.5 * u,
                                    color: _kMuted,
                                  ),
                                ),
                                SizedBox(height: 3 * u),
                                Text(
                                  _valueLine(_items[i]),
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14 * u,
                                    color: _kInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: 16 * u),
            Text(
              'Viewed, saved and claimed offers don’t appear here unless a shop confirmed the redemption.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 14 * u,
                height: 1.4,
                color: _kMuted,
              ),
            ),
            SizedBox(height: 18 * u),
            TapFeedback.sticker(
              onTap: _reportMissing,
              child: Container(
                height: 56 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.circular(18 * u),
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
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.flag_outlined, size: 20 * u, color: _kInk),
                    SizedBox(width: 9 * u),
                    Text(
                      'Report a missing redemption',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 16 * u,
                        color: _kInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
