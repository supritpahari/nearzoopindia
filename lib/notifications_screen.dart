import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'data_service.dart';
import 'home_screen.dart';
import 'offer_detail_screen.dart';
import 'phone_auth_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kRed = Color(0xFFFF4B2B);
const Color _kEarlierBg = Color(0xFFFBF0D9);
const Color _kEarlierBorder = Color(0xFFE7DCC2);

/// Notification inbox (design "Notification Inbox"): the customer's
/// `customerNotifications/{uid}/items` docs — unread under
/// "NEW · n" as sticker cards with a red dot, read under "EARLIER" as
/// quiet cards. "Mark all read" clears the unread state (and the home
/// bell badge); tapping an item marks it read and opens its offer.
/// Guests get the sign-in prompt (an inbox lives behind an account).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.offers,
    required this.fix,
    this.initialItems,
    this.locality = '',
    this.savedIds = const <String>{},
    this.onToggleSave,
    this.onOpenOffer,
    this.signedInPhone,
    this.dataService,
    this.phoneAuthService,
  });

  /// Catalogue (incl. expired) used to resolve an item's offerId.
  final List<HomeOffer> offers;
  final LatLng fix;
  final String locality;

  /// Pre-loaded items (tests / previews). When null and signed in,
  /// items stream live from [dataService].
  final List<CustomerNotification>? initialItems;

  final Set<String> savedIds;
  final ValueChanged<HomeOffer>? onToggleSave;

  /// Home's offer opener (keeps selection/saved in sync). When null,
  /// the screen pushes the offer detail itself.
  final ValueChanged<HomeOffer>? onOpenOffer;

  final String? signedInPhone;
  final NearZoopDataService? dataService;
  final PhoneAuthService? phoneAuthService;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<CustomerNotification> _items = <CustomerNotification>[];
  late final Set<String> _savedIds = Set<String>.from(widget.savedIds);
  StreamSubscription<List<CustomerNotification>>? _sub;
  bool _loaded = false;

  bool get _signedIn =>
      (widget.signedInPhone ?? '').isNotEmpty ||
      widget.initialItems != null ||
      (widget.dataService?.uid ?? '').isNotEmpty;

  List<CustomerNotification> get _unread =>
      _items.where((CustomerNotification n) => !n.read).toList();
  List<CustomerNotification> get _read =>
      _items.where((CustomerNotification n) => n.read).toList();

  @override
  void initState() {
    super.initState();
    trackScreen('notifications_inbox');
    if (widget.initialItems != null) {
      _items = List<CustomerNotification>.from(widget.initialItems!);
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
    _sub = service.watchCustomerNotifications().listen(
      (List<CustomerNotification> items) {
        if (!mounted) return;
        setState(() {
          _items = items;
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

  /// Optimistically flips items read locally, then persists (the one
  /// write the inbox rules allow). On failure the local state stays —
  /// the live stream will reconcile on the next snapshot.
  Future<void> _markRead(List<String> ids) async {
    if (ids.isEmpty) return;
    final Set<String> idSet = ids.toSet();
    setState(() {
      _items = <CustomerNotification>[
        for (final CustomerNotification n in _items)
          idSet.contains(n.id) ? n.copyWith(read: true) : n,
      ];
    });
    final NearZoopDataService? service = widget.dataService;
    if (service == null) return;
    try {
      await service.markCustomerNotificationsRead(ids);
    } catch (_) {
      // Guests/tests without a live service: local state is the truth.
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  HomeOffer? _resolveOffer(CustomerNotification item) {
    final String? offerId = item.offerId;
    if (offerId != null) {
      for (final HomeOffer o in widget.offers) {
        if (o.id == offerId) return o;
      }
    }
    if (item.shopUid != null) {
      for (final HomeOffer o in widget.offers) {
        if (o.shopUid == item.shopUid) return o;
      }
    }
    if (item.shopName != null) {
      for (final HomeOffer o in widget.offers) {
        if (o.shopName == item.shopName) return o;
      }
    }
    return null;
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
    final ValueChanged<HomeOffer>? external = widget.onOpenOffer;
    if (external != null) {
      external(offer);
      return;
    }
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
          allOffers: widget.offers,
          onOpenOffer: _openOffer,
          onSeeActiveOffers: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  Future<void> _openItem(CustomerNotification item) async {
    if (!item.read) await _markRead(<String>[item.id]);
    if (!mounted) return;
    if (item.kind == 'rate-offer') {
      _snack('Thanks — rating is coming soon.');
      return;
    }
    final HomeOffer? offer = _resolveOffer(item);
    if (offer != null) {
      await _openOffer(offer);
      return;
    }
    if (item.shopUid != null || item.shopName != null) {
      _snack('This shop’s offers are not nearby right now.');
    }
  }

  String _timeLabel(DateTime? at, DateTime now) {
    if (at == null) return '';
    final int days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(at.year, at.month, at.day)).inDays;
    if (days <= 0) {
      final int h24 = at.hour;
      final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
      final String ampm = h24 >= 12 ? 'PM' : 'AM';
      return '$h12:${at.minute.toString().padLeft(2, '0')} $ampm';
    }
    if (days == 1) return 'Yesterday';
    if (days < 7) {
      const List<String> daysShort = <String>[
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ];
      return daysShort[at.weekday - 1];
    }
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
    return '${at.day} ${months[at.month - 1]}';
  }

  ({IconData icon, Color bg, Color fg}) _iconFor(CustomerNotification item) {
    final String kind = item.kind.toLowerCase();
    final String title = item.title.toLowerCase();
    if (kind.contains('rate') || title == 'how was it?') {
      return (
        icon: Icons.star_outline,
        bg: const Color(0xFFFFEFD2),
        fg: const Color(0xFFDD6B00),
      );
    }
    if (kind.contains('ended') ||
        kind.contains('expired') ||
        title.contains('has ended') ||
        title.contains('no longer available')) {
      return (
        icon: Icons.close,
        bg: const Color(0xFFFFE3E3),
        fg: const Color(0xFFD92D20),
      );
    }
    if (kind.contains('report') || title.contains('report reviewed')) {
      return (
        icon: Icons.check,
        bg: const Color(0xFFDFF3E6),
        fg: const Color(0xFF1E9E5A),
      );
    }
    if (kind.contains('near') || title.contains('new offers near')) {
      return (
        icon: Icons.location_on_outlined,
        bg: const Color(0xFFFFEFD2),
        fg: _kInk,
      );
    }
    if (kind.contains('expir') ||
        kind.contains('ending') ||
        title.startsWith('ends in')) {
      return (
        icon: Icons.schedule,
        bg: const Color(0xFFFFEFD2),
        fg: const Color(0xFFDD6B00),
      );
    }
    if (kind.contains('new-offer') || kind.contains('offer')) {
      return (
        icon: Icons.storefront_outlined,
        bg: const Color(0xFFFFC631),
        fg: _kInk,
      );
    }
    return (
      icon: Icons.confirmation_number_outlined,
      bg: const Color(0xFFFFEFD2),
      fg: _kInk,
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
          insets.bottom + 24 * u,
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
                child: Text(
                  'Notifications',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 24 * u,
                    letterSpacing: -0.5 * u,
                    color: _kInk,
                  ),
                ),
              ),
              if (_unread.isNotEmpty)
                TapFeedback.link(
                  animate: false,
                  onTap: () => _markRead(_unread.map((n) => n.id).toList()),
                  child: Text(
                    'Mark all read',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 15 * u,
                      color: _kInk,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 22 * u),
          if (!_signedIn)
            _guestState(u)
          else if (!_loaded)
            _skeleton(u)
          else if (_items.isEmpty)
            _empty(u)
          else ...<Widget>[
            if (_unread.isNotEmpty) ...<Widget>[
              _sectionLabel(u, 'NEW  ·  ${_unread.length}'),
              SizedBox(height: 10 * u),
              for (int i = 0; i < _unread.length; i++) ...<Widget>[
                if (i > 0) SizedBox(height: 12 * u),
                _card(u, _unread[i], unread: true),
              ],
              SizedBox(height: 20 * u),
            ],
            if (_read.isNotEmpty) ...<Widget>[
              _sectionLabel(u, 'EARLIER'),
              SizedBox(height: 10 * u),
              for (int i = 0; i < _read.length; i++) ...<Widget>[
                if (i > 0) SizedBox(height: 12 * u),
                _card(u, _read[i], unread: false),
              ],
            ],
          ],
        ],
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

  Widget _card(double u, CustomerNotification item, {required bool unread}) {
    final ({IconData icon, Color bg, Color fg}) icon = _iconFor(item);
    final String time = _timeLabel(item.at, DateTime.now());
    return TapFeedback.sticker(
      onTap: () => _openItem(item),
      child: Container(
        decoration: BoxDecoration(
          color: unread ? _kWhite : _kEarlierBg,
          borderRadius: BorderRadius.circular(18 * u),
          border: Border.all(
            color: unread ? _kInk : _kEarlierBorder,
            width: unread ? 2 * u : 1.4 * u,
          ),
          boxShadow: unread
              ? <BoxShadow>[
                  BoxShadow(
                    color: _kInk,
                    offset: Offset(3 * u, 3 * u),
                    blurRadius: 0,
                  ),
                ]
              : null,
        ),
        padding: EdgeInsets.all(14 * u),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 48 * u,
              height: 48 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: icon.bg,
                borderRadius: BorderRadius.circular(14 * u),
              ),
              child: Icon(icon.icon, size: 22 * u, color: icon.fg),
            ),
            SizedBox(width: 14 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 16 * u,
                            height: 1.2,
                            color: _kInk,
                          ),
                        ),
                      ),
                      if (time.isNotEmpty) ...<Widget>[
                        SizedBox(width: 10 * u),
                        Text(
                          time,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w500,
                            fontSize: 13 * u,
                            color: _kMuted,
                          ),
                        ),
                      ],
                      if (unread) ...<Widget>[
                        SizedBox(width: 8 * u),
                        Padding(
                          padding: EdgeInsets.only(top: 5 * u),
                          child: Container(
                            width: 10 * u,
                            height: 10 * u,
                            decoration: const BoxDecoration(
                              color: _kRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if ((item.body ?? '').isNotEmpty) ...<Widget>[
                    SizedBox(height: 3 * u),
                    Text(
                      item.body!,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w400,
                        fontSize: 14 * u,
                        height: 1.35,
                        color: _kMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _skeleton(double u) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < 3; i++) ...<Widget>[
          if (i > 0) SizedBox(height: 12 * u),
          Container(
            height: 84 * u,
            decoration: BoxDecoration(
              color: _kEarlierBg,
              borderRadius: BorderRadius.circular(18 * u),
              border: Border.all(color: _kEarlierBorder, width: 1.4 * u),
            ),
          ),
        ],
      ],
    );
  }

  Widget _empty(double u) {
    return Padding(
      padding: EdgeInsets.only(top: 48 * u),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.confirmation_number_outlined,
            size: 44 * u,
            color: _kMuted,
          ),
          SizedBox(height: 14 * u),
          Text(
            'Nothing yet.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 22 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          Text(
            'Follow a shop and you’ll hear the moment they post a new offer.',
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

  Widget _guestState(double u) {
    return Padding(
      padding: EdgeInsets.only(top: 40 * u),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.confirmation_number_outlined,
            size: 44 * u,
            color: _kMuted,
          ),
          SizedBox(height: 14 * u),
          Text(
            'Sign in first.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 22 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          Text(
            'Your inbox of offers from shops you follow lives behind your account.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
              fontSize: 14.5 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 20 * u),
          SignInCta(
            label: 'Sign in',
            icon: Icons.arrow_forward,
            width: 200 * u,
            height: 54 * u,
            fontSize: 16 * u,
            onTap: () async {
              final bool? ok = await Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => SignInScreen(
                    phoneAuthService: widget.phoneAuthService,
                    title: 'Sign in to see your notifications',
                    subtitle: 'Sign in to see offers from shops you follow, expiry reminders and more.',
                  ),
                ),
              );
              if (!mounted || ok != true) return;
              // Home owns the identity now; pop back to it refreshed.
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }
}
