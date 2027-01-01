import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'src/image_cache.dart';

/// Firestore data layer for the customer app.
///
/// Mirrors the web app's contract (`ref/nearzoopweb/src/business/`):
/// - Offers come from the public `feed/` mirror collection — world-readable,
///   one doc per offer a customer may see. Shops/offers themselves stay
///   private, so this is the only offer data we may read.
/// - Saved offers live at `users/{uid}/savedOffers/{offerId}` (doc id =
///   offer id, `{offerId, savedAt}` body). Guests can't write there, so the
///   app signs in anonymously on first use — the uid is stable per install
///   and saves sync across devices when a real sign-in lands later.
/// - Distance/offset are derived client-side from the mirror's pin, exactly
///   like `CustomerHome.tsx` (haversine from the user's fix).

/// Great-circle distance in km between two lat/lng points.
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const double r = 6371.0;
  final double dLat = _rad(lat2 - lat1);
  final double dLng = _rad(lng2 - lng1);
  final double a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

double _rad(double deg) => deg * math.pi / 180.0;

const List<String> _kMonths = <String>[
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

/// "Ends 25 Oct" / "Ends today · 9:00 PM" — the card tag voice (web fmtDay).
String endsLabelFor(String? iso, DateTime now) {
  if (iso == null || iso.isEmpty) return 'Limited time';
  final DateTime? end = DateTime.tryParse(iso);
  if (end == null) return 'Ends $iso';
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime endDay = DateTime(end.year, end.month, end.day);
  if (endDay == today) {
    int hour = end.hour % 12;
    if (hour == 0) hour = 12;
    final String ampm = end.hour >= 12 ? 'PM' : 'AM';
    final String minute = end.minute.toString().padLeft(2, '0');
    return 'Ends today · $hour:$minute $ampm';
  }
  return 'Ends ${end.day} ${_kMonths[end.month - 1]}';
}

/// Tile palette by the mirror's `tileColor` key (web biz-otile classes).
const Map<String, ({int bg, int fg})> _kTilePalette =
    <String, ({int bg, int fg})>{
      'yellow': (bg: 0xFFFFC631, fg: 0xFF1B1A17),
      'red': (bg: 0xFFFF4B2B, fg: 0xFFFFFFFF),
      'pink': (bg: 0xFFFF7EB5, fg: 0xFF1B1A17),
      'green': (bg: 0xFF8FD694, fg: 0xFF1B1A17),
    };

/// Largest percentage in a discount label ("50% OFF" → 50) — the
/// Biggest-discount sort key. Non-percentage deals score 0.
double discountPctOf(String label) {
  double best = 0;
  for (final RegExpMatch m in RegExp(
    r'(\d+(?:\.\d+)?)\s*%',
  ).allMatches(label)) {
    final double? v = double.tryParse(m.group(1) ?? '');
    if (v != null && v > best) best = v;
  }
  return best;
}

/// Maps one `feed/` mirror doc to a [HomeOffer], or null when the customer
/// must not see it right now: not live (status window), shop paused, or the
/// shop's subscription has lapsed — judged from the mirror's own copied
/// fields, same as the web's `live` filter.
HomeOffer? feedDocToOffer(
  String docId,
  Map<String, dynamic> data, {
  required double fixLat,
  required double fixLng,
  required DateTime now,
}) {
  final String status = (data['status'] as String?) ?? 'live';
  if (status != 'live') return null;
  if (data['shopPaused'] == true) return null;
  final String? feeExp = data['feeExpiresAt'] as String?;
  if (feeExp != null &&
      feeExp.isNotEmpty &&
      feeExp.compareTo(now.toIso8601String()) <= 0) {
    return null;
  }
  final String? startsAt = data['startsAt'] as String?;
  if (startsAt != null && startsAt.isNotEmpty) {
    final DateTime? s = DateTime.tryParse(startsAt);
    if (s != null && s.isAfter(now)) return null;
  }
  final String? endsAt = data['endsAt'] as String?;
  // Expired offers are kept (flagged) instead of dropped: the Saved
  // tab still lists them under "No longer available", while every
  // other surface filters them out.
  bool expired = false;
  if (endsAt != null && endsAt.isNotEmpty) {
    final DateTime? e = DateTime.tryParse(endsAt);
    if (e != null && e.isBefore(now)) expired = true;
  }

  final String offerId = (data['offerId'] as String?) ?? docId;
  final String shopName = (data['shopName'] as String?) ?? 'Shop';
  final String category = (data['shopCategory'] as String?) ?? 'Nearby';
  final String label = ((data['discountLabel'] as String?) ?? '').trim();
  final String title = ((data['title'] as String?) ?? '').trim().isEmpty
      ? 'Untitled offer'
      : (data['title'] as String).trim();

  final String tileBig;
  final String tileSub;
  if (label.isEmpty) {
    tileBig = '—';
    tileSub = '';
  } else {
    final int sp = label.indexOf(' ');
    tileBig = sp == -1 ? label : label.substring(0, sp);
    tileSub = sp == -1 ? '' : label.substring(sp + 1);
  }

  final ({int bg, int fg}) palette =
      _kTilePalette[(data['tileColor'] as String?) ?? 'yellow'] ??
      _kTilePalette['yellow']!;

  final num? latN = data['lat'] as num?;
  final num? lngN = data['lng'] as num?;
  double distanceKm = 999;
  Offset offsetKm = const Offset(0, 0);
  if (latN != null && lngN != null) {
    distanceKm = haversineKm(fixLat, fixLng, latN.toDouble(), lngN.toDouble());
    // East/north km offset from the fix — positions the map pill.
    offsetKm = Offset(
      _rad(lngN.toDouble() - fixLng) * 6371.0 * math.cos(_rad(fixLat)),
      _rad(latN.toDouble() - fixLat) * 6371.0,
    );
  }

  String? fmtDay(String? iso) {
    final DateTime? d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return null;
    return '${d.day} ${_kMonths[d.month - 1]} ${d.year}';
  }

  String? fmtDateTime(String? iso) {
    final DateTime? d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return null;
    int hour = d.hour % 12;
    if (hour == 0) hour = 12;
    final String ampm = d.hour >= 12 ? 'PM' : 'AM';
    final String minute = d.minute.toString().padLeft(2, '0');
    return '${fmtDay(iso)}, $hour:$minute $ampm';
  }

  final List<dynamic> photosRaw = data['photos'] is List
      ? data['photos'] as List<dynamic>
      : const <dynamic>[];
  final String? photoUrl =
      (data['shopPhotoUrl'] as String?) ??
      (photosRaw.isNotEmpty ? photosRaw.first as String? : null);

  return HomeOffer(
    id: '${data['shopUid'] ?? ''}_$offerId',
    title: title,
    shopName: shopName,
    category: category,
    tileLabel: tileBig,
    tileSub: tileSub,
    tileColor: Color(palette.bg),
    tileForeground: Color(palette.fg),
    distanceKm: distanceKm,
    endsLabel: endsLabelFor(endsAt, now),
    pinLabel: tileBig,
    offsetKm: offsetKm,
    discount: discountPctOf(label),
    expired: expired,
    description: (data['description'] as String?)?.trim().isNotEmpty == true
        ? (data['description'] as String).trim()
        : null,
    startsLabel: fmtDay(data['startsAt'] as String?),
    startsAtIso: data['startsAt'] as String?,
    endsFullLabel: fmtDateTime(endsAt),
    endsAtIso: endsAt,
    redeemKind: data['redeemKind'] as String?,
    redeemCode: (data['redeemCode'] as String?)?.trim().isNotEmpty == true
        ? (data['redeemCode'] as String).trim()
        : null,
    redeemCustom: (data['redeemCustom'] as String?)?.trim().isNotEmpty == true
        ? (data['redeemCustom'] as String).trim()
        : null,
    shopUid: (data['shopUid'] as String?) ?? '',
    shopPhotoUrl: photoUrl,
    views: (data['views'] as num?)?.toInt() ?? 0,
    saves: (data['saves'] as num?)?.toInt() ?? 0,
  );
}

/// The signed-in customer's editable profile, from `users/{uid}.profile`
/// (the web app's contract — see customer.ts). All fields may be null
/// when the user hasn't set them yet.
class CustomerProfile {
  const CustomerProfile({this.name, this.email, this.photoUrl});

  final String? name;
  final String? email;
  final String? photoUrl;

  /// Parses a `users/{uid}` document (or null when it doesn't exist).
  factory CustomerProfile.fromUserDoc(Map<String, dynamic>? data) {
    final dynamic raw = data?['profile'];
    final Map<String, dynamic> profile = raw is Map<String, dynamic>
        ? raw
        : <String, dynamic>{};
    String? text(String key) {
      final dynamic v = profile[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    return CustomerProfile(
      name: text('name'),
      email: text('email'),
      photoUrl: text('photoUrl'),
    );
  }
}

/// Public shop record from `shops/{uid}` (world-readable per
/// firestore.rules) — the merchant-entered details behind the
/// Business details screen. Fields the merchant never set are null.
class ShopDetails {
  const ShopDetails({
    required this.shopUid,
    required this.name,
    this.category,
    this.address,
    this.phone,
    this.photoUrl,
    this.verified = false,
    this.onHoliday = false,
    this.lat,
    this.lng,
    this.todayHoursLabel,
    this.openNow,
  });

  final String shopUid;
  final String name;
  final String? category;
  final String? address;

  /// Customer phone, only when the shop opted to show it
  /// (`showPhone != false`, mirroring the web's ShopProfile).
  final String? phone;
  final String? photoUrl;
  final bool verified;
  final bool onHoliday;
  final double? lat;
  final double? lng;

  /// Today's window e.g. '12:00 PM – 11:00 PM', 'Closed today', or
  /// null when hours were never set.
  final String? todayHoursLabel;

  /// Whether `now` falls inside today's window (null = unknown).
  final bool? openNow;

  static String? _text(dynamic v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static String _fmtTime(String hhmm) {
    final List<String> parts = hhmm.split(':');
    final int h = int.tryParse(parts.first) ?? 0;
    final int m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final int h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
  }

  /// Parses a `shops/{uid}` doc (the web's ShopDraft shape).
  factory ShopDetails.fromDoc(String shopUid, Map<String, dynamic> data) {
    // Opening hours: {monSat: {opens, closes} | 'closed' | null, sunday: ...}
    String? todayLabel;
    bool? openNow;
    final dynamic hoursRaw = data['openingHours'];
    if (hoursRaw is Map<String, dynamic>) {
      final DateTime now = DateTime.now();
      final dynamic today = now.weekday == DateTime.sunday
          ? hoursRaw['sunday']
          : hoursRaw['monSat'];
      if (today == 'closed') {
        todayLabel = 'Closed today';
        openNow = false;
      } else if (today is Map<String, dynamic>) {
        final String opens = '${today['opens'] ?? ''}';
        final String closes = '${today['closes'] ?? ''}';
        if (opens.isNotEmpty && closes.isNotEmpty) {
          todayLabel = '${_fmtTime(opens)} – ${_fmtTime(closes)}';
          final int nowMins = now.hour * 60 + now.minute;
          int parseMins(String v) {
            final List<String> ps = v.split(':');
            return (int.tryParse(ps.first) ?? 0) * 60 +
                (ps.length > 1 ? int.tryParse(ps[1]) ?? 0 : 0);
          }

          final int o = parseMins(opens);
          final int c = parseMins(closes);
          openNow = c > o
              ? (nowMins >= o && nowMins < c)
              : (nowMins >= o || nowMins < c);
        }
      }
    }
    final bool showPhone = data['showPhone'] != false;
    return ShopDetails(
      shopUid: shopUid,
      name: _text(data['name']) ?? 'Shop',
      category: _text(data['category']),
      address: _text(data['address']),
      phone: showPhone ? _text(data['customerPhone']) : null,
      photoUrl: _text(data['shopPhotoUrl']),
      verified: data['verification'] == 'verified',
      onHoliday: data['holidayMode'] == true,
      lat: (data['lat'] as num?)?.toDouble(),
      lng: (data['lng'] as num?)?.toDouble(),
      todayHoursLabel: todayLabel,
      openNow: openNow,
    );
  }
}

/// One doc in the customer's in-app inbox
/// (`customerNotifications/{uid}/items`, written only by the server:
/// `new-offer` from /api/notify-followers, `rate-offer` from
/// /api/rate-prompt). The customer may flip `read` and nothing else.
class CustomerNotification {
  const CustomerNotification({
    required this.id,
    required this.kind,
    required this.title,
    this.body,
    this.shopUid,
    this.shopName,
    this.offerId,
    this.offerTitle,
    this.read = false,
    this.at,
  });

  final String id;
  final String kind;
  final String title;
  final String? body;
  final String? shopUid;
  final String? shopName;
  final String? offerId;
  final String? offerTitle;
  final bool read;
  final DateTime? at;

  CustomerNotification copyWith({bool? read}) => CustomerNotification(
    id: id,
    kind: kind,
    title: title,
    body: body,
    shopUid: shopUid,
    shopName: shopName,
    offerId: offerId,
    offerTitle: offerTitle,
    read: read ?? this.read,
    at: at,
  );

  static String? _text(dynamic v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  factory CustomerNotification.fromDoc(String id, Map<String, dynamic> data) {
    DateTime? at;
    final dynamic rawAt = data['at'];
    if (rawAt is Timestamp) at = rawAt.toDate();
    return CustomerNotification(
      id: id,
      kind: _text(data['kind']) ?? '',
      title: _text(data['title']) ?? 'Notification',
      body: _text(data['body']),
      shopUid: _text(data['shopUid']),
      shopName: _text(data['shopName']),
      offerId: _text(data['offerId']),
      offerTitle: _text(data['offerTitle']),
      read: data['read'] == true,
      at: at,
    );
  }
}

/// Lifecycle of a claimed coupon — the web's `couponState` precedence:
/// used wins over revoked, revoked wins over expired.
enum CouponState { valid, used, expired, revoked }

/// A claimed coupon — one server doc per code at `coupons/{code}`
/// (the doc id IS the code, so the merchant's scan is a single get).
/// The QR on the pass encodes only [code]; this doc is the source of
/// truth for worth, window, and used/revoked state. Everything the
/// pass needs is copied onto the doc at claim time.
class CouponRecord {
  const CouponRecord({
    required this.code,
    required this.shopUid,
    required this.shopName,
    required this.offerId,
    required this.offerTitle,
    this.discountLabel,
    required this.customerUid,
    required this.claimedAt,
    this.endsAt,
    this.usedAt,
    this.usedBy,
    this.revokedAt,
  });

  final String code;
  final String shopUid;
  final String shopName;
  final String offerId;
  final String offerTitle;
  final String? discountLabel;
  final String customerUid;
  final String claimedAt;
  final String? endsAt;
  final String? usedAt;
  final String? usedBy;
  final String? revokedAt;

  /// The coupon's usable window: 24 h from the server-stamped
  /// [claimedAt], capped at the offer's [endsAt] when sooner.
  DateTime? get validUntil {
    final DateTime? claimed = DateTime.tryParse(claimedAt)?.toLocal();
    final DateTime? claimBound = claimed?.add(const Duration(hours: 24));
    final DateTime? offerEnd = endsAt == null
        ? null
        : DateTime.tryParse(endsAt!)?.toLocal();
    if (claimBound == null) return offerEnd;
    if (offerEnd == null || claimBound.isBefore(offerEnd)) return claimBound;
    return offerEnd;
  }

  CouponState stateAt(DateTime now) {
    if (usedAt != null) return CouponState.used;
    if (revokedAt != null) return CouponState.revoked;
    final DateTime? until = validUntil;
    if (until != null && until.isBefore(now)) return CouponState.expired;
    return CouponState.valid;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'shopUid': shopUid,
    'shopName': shopName,
    'offerId': offerId,
    'offerTitle': offerTitle,
    if (discountLabel != null) 'discountLabel': discountLabel,
    'customerUid': customerUid,
    'claimedAt': claimedAt,
    'endsAt': endsAt,
    'usedAt': usedAt,
    'usedBy': usedBy,
    'revokedAt': revokedAt,
  };

  static String _str(dynamic v) => v is String ? v : '';

  static String? _maybeStr(dynamic v) => v is String && v.isNotEmpty ? v : null;

  factory CouponRecord.fromDoc(String code, Map<String, dynamic> data) =>
      CouponRecord(
        code: code,
        shopUid: _str(data['shopUid']),
        shopName: _str(data['shopName']),
        offerId: _str(data['offerId']),
        offerTitle: _str(data['offerTitle']),
        discountLabel: _maybeStr(data['discountLabel']),
        customerUid: _str(data['customerUid']),
        claimedAt: _str(data['claimedAt']),
        endsAt: _maybeStr(data['endsAt']),
        usedAt: _maybeStr(data['usedAt']),
        usedBy: _maybeStr(data['usedBy']),
        revokedAt: _maybeStr(data['revokedAt']),
      );
}

/// Notification preferences (design: notification settings) —
/// stored under `users/{uid}.profile.notificationPrefs` (the rules
/// only allow `profile`/`email`/`whatsappNumber` top-level keys, and
/// the profile map is the app's own merge target). Defaults match
/// the design: everything on except report updates, quiet hours
/// 10:00 PM – 8:00 AM.
class NotificationPrefs {
  const NotificationPrefs({
    this.all = true,
    this.nearby = true,
    this.savedEnding = true,
    this.followedShops = true,
    this.couponReminders = true,
    this.reportUpdates = false,
    this.quietEnabled = true,
    this.quietStartMin = 22 * 60,
    this.quietEndMin = 8 * 60,
  });

  final bool all;
  final bool nearby;
  final bool savedEnding;
  final bool followedShops;
  final bool couponReminders;
  final bool reportUpdates;
  final bool quietEnabled;

  /// Minutes since midnight (e.g. 22:00 → 1320). Window may wrap
  /// midnight (start > end).
  final int quietStartMin;
  final int quietEndMin;

  bool categoryEnabled(bool category) => all && category;

  bool isQuietAt(DateTime t) {
    if (!quietEnabled || quietStartMin == quietEndMin) return false;
    final int mins = t.hour * 60 + t.minute;
    if (quietStartMin < quietEndMin) {
      return mins >= quietStartMin && mins < quietEndMin;
    }
    return mins >= quietStartMin || mins < quietEndMin;
  }

  NotificationPrefs copyWith({
    bool? all,
    bool? nearby,
    bool? savedEnding,
    bool? followedShops,
    bool? couponReminders,
    bool? reportUpdates,
    bool? quietEnabled,
    int? quietStartMin,
    int? quietEndMin,
  }) => NotificationPrefs(
    all: all ?? this.all,
    nearby: nearby ?? this.nearby,
    savedEnding: savedEnding ?? this.savedEnding,
    followedShops: followedShops ?? this.followedShops,
    couponReminders: couponReminders ?? this.couponReminders,
    reportUpdates: reportUpdates ?? this.reportUpdates,
    quietEnabled: quietEnabled ?? this.quietEnabled,
    quietStartMin: quietStartMin ?? this.quietStartMin,
    quietEndMin: quietEndMin ?? this.quietEndMin,
  );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'all': all,
    'nearby': nearby,
    'savedEnding': savedEnding,
    'followedShops': followedShops,
    'couponReminders': couponReminders,
    'reportUpdates': reportUpdates,
    'quietEnabled': quietEnabled,
    'quietStartMin': quietStartMin,
    'quietEndMin': quietEndMin,
  };

  factory NotificationPrefs.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const NotificationPrefs();
    bool b(String k, bool dflt) => map[k] is bool ? map[k] as bool : dflt;
    int i(String k, int dflt) => map[k] is num ? (map[k] as num).toInt() : dflt;
    return NotificationPrefs(
      all: b('all', true),
      nearby: b('nearby', true),
      savedEnding: b('savedEnding', true),
      followedShops: b('followedShops', true),
      couponReminders: b('couponReminders', true),
      reportUpdates: b('reportUpdates', false),
      quietEnabled: b('quietEnabled', true),
      quietStartMin: i('quietStartMin', 22 * 60),
      quietEndMin: i('quietEndMin', 8 * 60),
    );
  }
}

/// One shop-confirmed redemption (`redemptions/{id}` — written by
/// the merchant's scanner). [value] is the discount as the shop
/// stated it ("₹80", "₹80 off"); null when they stated none.
class RedemptionRecord {
  const RedemptionRecord({
    required this.id,
    required this.code,
    required this.shopUid,
    required this.shopName,
    required this.offerId,
    required this.offerTitle,
    this.discountLabel,
    this.value,
    this.note,
    this.at,
  });

  final String id;
  final String code;
  final String shopUid;
  final String shopName;
  final String offerId;
  final String offerTitle;
  final String? discountLabel;
  final String? value;
  final String? note;
  final DateTime? at;

  static String _str(dynamic v) => v is String ? v : '';

  static String? _maybe(dynamic v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  factory RedemptionRecord.fromDoc(String id, Map<String, dynamic> data) {
    DateTime? at;
    final dynamic raw = data['at'];
    if (raw is Timestamp) at = raw.toDate();
    return RedemptionRecord(
      id: id,
      code: _str(data['code']),
      shopUid: _str(data['shopUid']),
      shopName: _str(data['shopName']),
      offerId: _str(data['offerId']),
      offerTitle: _str(data['offerTitle']),
      discountLabel: _maybe(data['discountLabel']),
      value: _maybe(data['value']),
      note: _maybe(data['note']),
      at: at,
    );
  }
}

/// One followed shop from `follows/{uid}/shops/{shopUid}` (the
/// customer's own index; shop fields denormalised at follow time).
class FollowingShop {
  const FollowingShop({
    required this.shopUid,
    required this.shopName,
    this.category,
    this.photoUrl,
  });

  final String shopUid;
  final String shopName;
  final String? category;
  final String? photoUrl;
}

/// First rupee amount in [text] ("₹80 off" → 80), or null when the
/// text states no numeric value ("free", "buy 1 get 1").
int? parseRupeeAmount(String? text) {
  if (text == null) return null;
  final Match? m = RegExp(r'₹\s*([\d,]+)').firstMatch(text);
  if (m == null) return null;
  return int.tryParse(m.group(1)!.replaceAll(',', ''));
}

/// A shop review (`shops/{uid}/reviews/{offerId}_{customerUid}`,
/// the web's `ReviewRecord`). `rating` is the shop rating;
/// `offerRating` is optional. Reviews are publicly readable.
class ReviewRecord {
  const ReviewRecord({
    required this.id,
    required this.customerUid,
    required this.shopUid,
    this.offerId,
    required this.rating,
    this.offerRating,
    this.comment,
    this.customerName,
    this.createdAt,
  });

  final String id;
  final String customerUid;
  final String shopUid;
  final String? offerId;
  final int rating;
  final int? offerRating;
  final String? comment;
  final String? customerName;
  final DateTime? createdAt;

  factory ReviewRecord.fromDoc(String id, Map<String, dynamic> d) {
    DateTime? createdAt;
    final dynamic raw = d['createdAt'];
    if (raw is Timestamp) createdAt = raw.toDate();
    return ReviewRecord(
      id: id,
      customerUid: (d['customerUid'] as String?) ?? '',
      shopUid: (d['shopUid'] as String?) ?? '',
      offerId: d['offerId'] as String?,
      rating: (d['rating'] as num?)?.toInt() ?? 0,
      offerRating: (d['offerRating'] as num?)?.toInt(),
      comment: d['comment'] as String?,
      customerName: d['customerName'] as String?,
      createdAt: createdAt,
    );
  }
}

/// Owns the live feed + saved-offers subscriptions and the anonymous
/// customer identity. Construct once (HomeScreen does); call [dispose].
class NearZoopDataService {
  NearZoopDataService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseStorage? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirebaseStorage _storage;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _feedSub;
  String? _uid;

  String? get uid => _uid;

  /// Identity for the UI: null while anonymous/guest, else the phone
  /// number. Emits on auth changes (sign-in links the anonymous uid, so
  /// saved offers carry over without resubscribing).
  Stream<String?> watchSignedInPhone() {
    try {
      return _auth.authStateChanges().map((User? u) {
        if (u == null || u.isAnonymous) return null;
        _uid = u.uid;
        return u.phoneNumber;
      });
    } catch (_) {
      return Stream<String?>.value(null);
    }
  }

  /// The `userType` flag for a `users/{uid}` doc: preserves any
  /// existing role ('business' is admin-set when a shop verifies),
  /// otherwise the account's default — 'user'.
  static String resolveUserTypeFlag(Object? existing) =>
      existing is String && existing.isNotEmpty ? existing : 'user';

  /// Ensures the signed-in (non-anonymous) account carries
  /// `userType: 'user'` on `users/{uid}` — stamped when a new
  /// account is created (phone sign-in, including anonymous →
  /// phone linking, which Firebase doesn't flag as a new user) and
  /// backfilled for older accounts missing it. Never overwrites an
  /// existing role. Best-effort: returns the flag, or null when
  /// signed out/anonymous/unavailable.
  Future<String?> ensureUserType() async {
    try {
      final User? u = _auth.currentUser;
      if (u == null || u.isAnonymous) return null;
      _uid = u.uid;
      final DocumentReference<Map<String, dynamic>> ref = _firestore
          .collection('users')
          .doc(u.uid);
      final DocumentSnapshot<Map<String, dynamic>> snap = await ref.get();
      final String flag = resolveUserTypeFlag(snap.data()?['userType']);
      if (snap.data()?['userType'] == flag) return flag;
      await ref.set(<String, dynamic>{
        'userType': flag,
      }, SetOptions(merge: true));
      return flag;
    } catch (_) {
      return null;
    }
  }

  /// Current signed-in phone WITHOUT subscribing (initial You-tab state).
  String? get signedInPhone {
    try {
      final User? u = _auth.currentUser;
      if (u == null || u.isAnonymous) return null;
      _uid = u.uid;
      return u.phoneNumber;
    } catch (_) {
      return null;
    }
  }

  /// Live profile for the signed-in user (`users/{uid}.profile`), or
  /// null while signed out/anonymous. Emits again when auth identity
  /// changes (anonymous -> phone link keeps the same uid).
  Stream<CustomerProfile?> watchProfile() async* {
    try {
      await for (final User? u in _auth.authStateChanges()) {
        if (u == null || u.isAnonymous) {
          _uid = u?.uid;
          yield null;
          continue;
        }
        _uid = u.uid;
        yield* _firestore
            .collection('users')
            .doc(u.uid)
            .snapshots()
            .map(
              (DocumentSnapshot<Map<String, dynamic>> snap) =>
                  snap.exists ? CustomerProfile.fromUserDoc(snap.data()) : null,
            );
      }
    } catch (_) {
      yield null;
    }
  }

  /// Live notification prefs from `users/{uid}.profile`, falling
  /// back to design defaults while signed out / on error. Streams
  /// for anonymous uids too (per-device install identity).
  Stream<NotificationPrefs> watchNotificationPrefs() async* {
    try {
      await for (final User? u in _auth.authStateChanges()) {
        final String? uid = u?.uid ?? _uid;
        if (uid == null) {
          yield const NotificationPrefs();
          continue;
        }
        _uid = uid;
        yield* _firestore.collection('users').doc(uid).snapshots().map((
          DocumentSnapshot<Map<String, dynamic>> snap,
        ) {
          if (!snap.exists) return const NotificationPrefs();
          final dynamic profile = snap.data()?['profile'];
          if (profile is! Map<String, dynamic>) {
            return const NotificationPrefs();
          }
          final dynamic prefs = profile['notificationPrefs'];
          return prefs is Map<String, dynamic>
              ? NotificationPrefs.fromMap(prefs)
              : const NotificationPrefs();
        });
      }
    } catch (_) {
      yield const NotificationPrefs();
    }
  }

  /// Persists notification prefs into `users/{uid}.profile`
  /// (merge — other profile fields are never clobbered).
  Future<void> saveNotificationPrefs(NotificationPrefs prefs) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('No signed-in user to save for.');
    await _firestore.collection('users').doc(uid).set(<String, dynamic>{
      'profile': <String, dynamic>{
        'notificationPrefs': prefs.toMap(),
        'stampMs': DateTime.now().millisecondsSinceEpoch,
      },
    }, SetOptions(merge: true));
  }

  /// Merges editable fields into `users/{uid}.profile` (creating the
  /// doc if missing). Only non-null arguments are written, so unset
  /// fields are never clobbered; pass '' to clear email/photoUrl.
  Future<void> saveProfile({
    String? name,
    String? email,
    String? photoUrl,
  }) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('No signed-in user to save profile for.');
    final Map<String, dynamic> profile = <String, dynamic>{
      'stampMs': DateTime.now().millisecondsSinceEpoch,
    };
    if (name != null) profile['name'] = name;
    if (email != null) profile['email'] = email;
    if (photoUrl != null) profile['photoUrl'] = photoUrl;
    await _firestore.collection('users').doc(uid).set(<String, dynamic>{
      'profile': profile,
    }, SetOptions(merge: true));
  }

  /// Uploads a profile picture to `users/{uid}/profile/avatar.jpg`
  /// (owner-only per storage.rules) and returns its download URL.
  Future<String> uploadProfilePicture(
    Uint8List bytes, {
    required String contentType,
  }) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) {
      throw StateError('No signed-in user to upload a picture for.');
    }
    final Reference ref = _storage.ref('users/$uid/profile/avatar.jpg');
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    final String url = await ref.getDownloadURL();
    // The download URL is stable across re-uploads — evict the cached
    // copy so the new picture shows immediately everywhere.
    await evictCachedImage(url);
    return url;
  }

  /// Signs in anonymously if needed (idempotent; the uid persists per
  /// install). Returns the uid, or null when auth is unavailable — e.g.
  /// widgets tests with no Firebase app.
  Future<String?> ensureSignedIn() async {
    try {
      final User? current = _auth.currentUser;
      if (current != null) {
        _uid = current.uid;
        return current.uid;
      }
      final UserCredential cred = await _auth.signInAnonymously();
      _uid = cred.user?.uid;
      return _uid;
    } catch (_) {
      return null;
    }
  }

  /// Live offers from the `feed/` mirror. Errors surface on the stream so
  /// the UI can show an honest state instead of sample data pretending to
  /// be real. [fixLat]/[fixLng] are captured per snapshot — Home restarts
  /// the subscription when its fix changes.
  Stream<List<HomeOffer>> watchFeed({
    required double fixLat,
    required double fixLng,
  }) {
    late StreamController<List<HomeOffer>> controller;
    controller = StreamController<List<HomeOffer>>(
      onListen: () {
        _feedSub = _firestore
            .collection('feed')
            .snapshots()
            .listen(
              (QuerySnapshot<Map<String, dynamic>> snap) {
                final DateTime now = DateTime.now();
                final List<HomeOffer> offers = <HomeOffer>[];
                for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
                    in snap.docs) {
                  final HomeOffer? o = feedDocToOffer(
                    doc.id,
                    doc.data(),
                    fixLat: fixLat,
                    fixLng: fixLng,
                    now: now,
                  );
                  if (o != null) offers.add(o);
                }
                if (!controller.isClosed) controller.add(offers);
              },
              onError: (Object e) {
                if (!controller.isClosed) controller.addError(e);
              },
            );
      },
      onCancel: () async {
        await _feedSub?.cancel();
        _feedSub = null;
      },
    );
    return controller.stream;
  }

  /// Live set of saved offer ids (`users/{uid}/savedOffers`). Empty while
  /// signed out / on error — mirrors don't throw into the UI.
  Stream<Set<String>> watchSaved() {
    late StreamController<Set<String>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? sub;
    controller = StreamController<Set<String>>(
      onListen: () async {
        // Re-read the live uid: phone sign-in may have linked the
        // anonymous user since ensureSignedIn ran.
        final String? uid = _uid ?? await ensureSignedIn();
        if (!mountedAlive(controller)) return;
        if (uid == null) {
          controller.add(<String>{});
          return;
        }
        sub = _firestore
            .collection('users')
            .doc(uid)
            .collection('savedOffers')
            .snapshots()
            .listen(
              (QuerySnapshot<Map<String, dynamic>> snap) {
                if (!controller.isClosed) {
                  controller.add(snap.docs.map((d) => d.id).toSet());
                }
              },
              onError: (Object _) {
                if (!controller.isClosed) controller.add(<String>{});
              },
            );
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  /// Adds/removes one saved offer. Fire-and-forget from the UI: the live
  /// [watchSaved] stream is the source of truth, and Firestore queues the
  /// write offline. No-ops while signed out (guests can't write — the UI
  /// keeps the local optimistic state).
  Future<void> setSaved(String offerId, bool save) async {
    final String? uid = _uid ?? await ensureSignedIn();
    if (uid == null) return;
    final DocumentReference<Map<String, dynamic>> ref = _firestore
        .collection('users')
        .doc(uid)
        .collection('savedOffers')
        .doc(offerId);
    try {
      if (save) {
        await ref.set(<String, dynamic>{
          'offerId': offerId,
          'savedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } else {
        await ref.delete();
      }
    } catch (_) {
      // Offline queue / rules hiccup — the local toggle already happened;
      // the next snapshot reconciles.
    }
  }

  void dispose() {
    _feedSub?.cancel();
  }

  /// Claims a coupon for the signed-in user: writes `coupons/{code}`
  /// (same contract as the web's `claimCoupon` — one doc per code,
  /// created in a transaction so a collision draws a fresh code) and
  /// returns the code (`NZ-XXXX-XXX`) to show/type at the counter.
  Future<String> claimCoupon({
    required String shopUid,
    required String shopName,
    required String offerId,
    required String offerTitle,
    String? discountLabel,
    String? endsAtIso,
  }) async {
    final String? customerUid = _auth.currentUser?.uid ?? _uid;
    if (customerUid == null) {
      throw StateError('Sign in to claim this coupon.');
    }
    if (customerUid == shopUid) {
      throw StateError('You cannot claim an offer from your own shop.');
    }
    const String alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
    final math.Random random = math.Random.secure();
    String chunk(int n) => List<String>.generate(
      n,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
    final String now = DateTime.now().toUtc().toIso8601String();
    for (int attempt = 0; attempt < 6; attempt++) {
      final String code = 'NZ-${chunk(4)}-${chunk(3)}';
      final DocumentReference<Map<String, dynamic>> ref = _firestore
          .collection('coupons')
          .doc(code);
      final bool created = await _firestore.runTransaction((
        Transaction tx,
      ) async {
        final DocumentSnapshot<Map<String, dynamic>> existing = await tx.get(
          ref,
        );
        if (existing.exists) return false;
        tx.set(ref, <String, dynamic>{
          'shopUid': shopUid,
          'shopName': shopName,
          'offerId': offerId,
          'offerTitle': offerTitle,
          if (discountLabel != null && discountLabel.isNotEmpty)
            'discountLabel': discountLabel,
          'customerUid': customerUid,
          'claimedAt': now,
          'endsAt': endsAtIso,
          'usedAt': null,
          'usedBy': null,
          'revokedAt': null,
        });
        return true;
      });
      if (created) return code;
    }
    throw StateError('Could not allocate a coupon code. Try again.');
  }

  /// One-time read of the public shop doc for the Business details
  /// screen. Null when the shop/doc doesn't exist or Firebase is
  /// unavailable (tests) — callers fall back to offer-derived info.
  Future<ShopDetails?> fetchShopDetails(String shopUid) async {
    if (shopUid.isEmpty) return null;
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap = await _firestore
          .collection('shops')
          .doc(shopUid)
          .get();
      if (!snap.exists) return null;
      return ShopDetails.fromDoc(shopUid, snap.data() ?? <String, dynamic>{});
    } catch (_) {
      return null;
    }
  }

  /// The code of this user's existing coupon for [offerId], if any
  /// (single-field query, filtered client-side — same as the web).
  /// Null when none exists. Throws on failure so the UI doesn't
  /// blindly double-claim.
  Future<String?> findMyCouponCode(String offerId) async {
    final String? customerUid = _auth.currentUser?.uid ?? _uid;
    if (customerUid == null) return null;
    final QuerySnapshot<Map<String, dynamic>> snap = await _firestore
        .collection('coupons')
        .where('customerUid', isEqualTo: customerUid)
        .get();
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
      if (doc.data()['offerId'] == offerId) return doc.id;
    }
    return null;
  }

  /// The scanner's single lookup seam — by code, or nothing (the
  /// web's `lookupCoupon`). The pass screen uses this/stream below so
  /// the shown coupon is always the server doc, never local state.
  Future<CouponRecord?> fetchCoupon(String code) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> snap = await _firestore
          .collection('coupons')
          .doc(code)
          .get();
      if (!snap.exists) return null;
      return CouponRecord.fromDoc(code, snap.data() ?? <String, dynamic>{});
    } catch (_) {
      return null;
    }
  }

  /// Live coupon doc by code — the pass re-renders the moment the
  /// shop scans it (used) or withdraws it (revoked). Emits null when
  /// the doc doesn't exist; errors surface so the UI can fall back to
  /// its last cached server snapshot (the offline design).
  Stream<CouponRecord?> watchCoupon(String code) {
    return _firestore
        .collection('coupons')
        .doc(code)
        .snapshots()
        .map(
          (DocumentSnapshot<Map<String, dynamic>> snap) => snap.exists
              ? CouponRecord.fromDoc(code, snap.data() ?? <String, dynamic>{})
              : null,
        );
  }

  /// This user's coupon record for [offerId] (full doc, not just the
  /// code) — backs the already-claimed sheet's "Open my coupon".
  Future<CouponRecord?> findMyCoupon(String offerId) async {
    final String? customerUid = _auth.currentUser?.uid ?? _uid;
    if (customerUid == null) return null;
    final QuerySnapshot<Map<String, dynamic>> snap = await _firestore
        .collection('coupons')
        .where('customerUid', isEqualTo: customerUid)
        .get();
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
      if (doc.data()['offerId'] == offerId) {
        return CouponRecord.fromDoc(doc.id, doc.data());
      }
    }
    return null;
  }

  /// All coupons this user claimed, newest claim first (the web's
  /// `listMyCoupons`, streamed). Guests (anonymous) get [].
  Stream<List<CouponRecord>> watchMyCoupons() async* {
    try {
      await for (final User? u in _auth.authStateChanges()) {
        if (u == null || u.isAnonymous) {
          yield <CouponRecord>[];
          continue;
        }
        _uid = u.uid;
        yield* _firestore
            .collection('coupons')
            .where('customerUid', isEqualTo: u.uid)
            .snapshots()
            .map((QuerySnapshot<Map<String, dynamic>> snap) {
              final List<CouponRecord> list =
                  snap.docs
                      .map(
                        (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                            CouponRecord.fromDoc(doc.id, doc.data()),
                      )
                      .toList()
                    ..sort(
                      (CouponRecord a, CouponRecord b) =>
                          b.claimedAt.compareTo(a.claimedAt),
                    );
              return list;
            });
      }
    } catch (_) {
      yield <CouponRecord>[];
    }
  }

  /// Shop-confirmed redemptions for this user, newest first.
  Stream<List<RedemptionRecord>> watchMyRedemptions() async* {
    try {
      await for (final User? u in _auth.authStateChanges()) {
        if (u == null || u.isAnonymous) {
          yield <RedemptionRecord>[];
          continue;
        }
        _uid = u.uid;
        yield* _firestore
            .collection('redemptions')
            .where('customerUid', isEqualTo: u.uid)
            .limit(100)
            .snapshots()
            .map((QuerySnapshot<Map<String, dynamic>> snap) {
              final List<RedemptionRecord> list =
                  snap.docs
                      .map(
                        (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                            RedemptionRecord.fromDoc(doc.id, doc.data()),
                      )
                      .toList()
                    ..sort(
                      (RedemptionRecord a, RedemptionRecord b) =>
                          (b.at?.millisecondsSinceEpoch ?? 0).compareTo(
                            a.at?.millisecondsSinceEpoch ?? 0,
                          ),
                    );
              return list;
            });
      }
    } catch (_) {
      yield <RedemptionRecord>[];
    }
  }

  /// Files a customer report on an offer — the web's `saveReport`
  /// batch verbatim: the report under the shop plus its paired
  /// "New customer report" inbox doc (same id; the rules pin the
  /// pair). Returns the report doc id.
  Future<String> submitReport({
    required String shopUid,
    required String offerId,
    required String offerTitle,
    required String reason,
    String note = '',
  }) async {
    final String title = offerTitle.trim().isEmpty
        ? 'Untitled offer'
        : offerTitle.trim();
    final DocumentReference<Map<String, dynamic>> reportRef = _firestore
        .collection('shops')
        .doc(shopUid)
        .collection('reports')
        .doc();
    final WriteBatch batch = _firestore.batch();
    batch.set(reportRef, <String, dynamic>{
      'offerId': offerId,
      'offerTitle': title,
      'reason': reason,
      'note': note.trim(),
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(
      _firestore
          .collection('shops')
          .doc(shopUid)
          .collection('notifications')
          .doc(reportRef.id),
      <String, dynamic>{
        'kind': 'report',
        'title': 'New customer report',
        'body': '$reason · $title',
        'at': FieldValue.serverTimestamp(),
        'read': false,
      },
    );
    await batch.commit();
    return reportRef.id;
  }

  /// Reports a redemption the shop never confirmed
  /// (`redemption_reports` — customer files, shop resolves).
  Future<void> reportMissingRedemption({
    required String shopUid,
    required String shopName,
    required String offerTitle,
    String offerId = '',
    String code = '',
    String note = '',
  }) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('Sign in to report this.');
    await _firestore.collection('redemption_reports').add(<String, dynamic>{
      'customerUid': uid,
      'shopUid': shopUid,
      'shopName': shopName,
      'offerId': offerId,
      'offerTitle': offerTitle,
      'code': code,
      'note': note.trim(),
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Sends a support message (`supportRequests/{id}`). Returns the
  /// human ref, e.g. `NZ-20418`.
  Future<String> submitSupportRequest({
    required String message,
    String appVersion = '',
    String platformLabel = '',
  }) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('Sign in to contact support.');
    final DocumentReference<Map<String, dynamic>> ref = _firestore
        .collection('supportRequests')
        .doc();
    await ref.set(<String, dynamic>{
      'customerUid': uid,
      'message': message.trim(),
      'appVersion': appVersion,
      'platform': platformLabel,
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
    final String digits = ref.id.replaceAll(RegExp(r'[^0-9]'), '');
    final String tail = digits.length >= 5
        ? digits.substring(digits.length - 5)
        : digits.padLeft(5, '0');
    return 'NZ-$tail';
  }

  /// Shops this user follows (`follows/{uid}/shops`), live.
  Stream<List<FollowingShop>> watchFollowing() async* {
    try {
      await for (final User? u in _auth.authStateChanges()) {
        if (u == null || u.isAnonymous) {
          yield <FollowingShop>[];
          continue;
        }
        _uid = u.uid;
        yield* _firestore
            .collection('follows')
            .doc(u.uid)
            .collection('shops')
            .snapshots()
            .map((QuerySnapshot<Map<String, dynamic>> snap) {
              return snap.docs.map((
                QueryDocumentSnapshot<Map<String, dynamic>> doc,
              ) {
                final Map<String, dynamic> d = doc.data();
                return FollowingShop(
                  shopUid: doc.id,
                  shopName:
                      (d['shopName'] as String?)?.trim().isNotEmpty == true
                      ? (d['shopName'] as String).trim()
                      : 'Shop',
                  category: d['shopCategory'] as String?,
                  photoUrl: d['shopPhotoUrl'] as String?,
                );
              }).toList();
            });
      }
    } catch (_) {
      yield <FollowingShop>[];
    }
  }

  /// Follows a shop — both indexes in one batch (the web's
  /// `followShop`): the customer's row and the shop's follower row
  /// (which is what lets `notify-followers` fan out to this user).
  Future<void> followShop({
    required String shopUid,
    required String shopName,
    String? category,
    String? photoUrl,
  }) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('Sign in to follow shops.');
    final WriteBatch batch = _firestore.batch();
    batch.set(
      _firestore
          .collection('follows')
          .doc(uid)
          .collection('shops')
          .doc(shopUid),
      <String, dynamic>{
        'followedAt': FieldValue.serverTimestamp(),
        'shopName': shopName,
        if (category != null && category.isNotEmpty) 'shopCategory': category,
        if (photoUrl != null && photoUrl.isNotEmpty) 'shopPhotoUrl': photoUrl,
      },
    );
    batch.set(
      _firestore
          .collection('shops')
          .doc(shopUid)
          .collection('followers')
          .doc(uid),
      <String, dynamic>{'followedAt': FieldValue.serverTimestamp()},
    );
    await batch.commit();
  }

  /// Unfollows a shop — both index rows in one batch.
  Future<void> unfollowShop(String shopUid) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) return;
    final WriteBatch batch = _firestore.batch();
    batch.delete(
      _firestore
          .collection('follows')
          .doc(uid)
          .collection('shops')
          .doc(shopUid),
    );
    batch.delete(
      _firestore
          .collection('shops')
          .doc(shopUid)
          .collection('followers')
          .doc(uid),
    );
    await batch.commit();
  }

  /// Requests account deletion (design: OTP-confirmed, completes
  /// within 30 days): stamps `profile.deletionRequestedAt` + ref on
  /// the user doc, signs out, and returns the `DEL-xxxx` ref. The
  /// irreversible purge itself runs server-side (Admin SDK) — the
  /// rules forbid client deletes on `users/{uid}`.
  Future<String> requestAccountDeletion() async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('Sign in to delete your account.');
    final String digits = uid.hashCode.abs().toString();
    final String ref =
        'DEL-${digits.substring(0, digits.length < 4 ? digits.length : 4).padLeft(4, '0')}';
    await _firestore.collection('users').doc(uid).set(<String, dynamic>{
      'profile': <String, dynamic>{
        'deletionRequestedAt': DateTime.now().toUtc().toIso8601String(),
        'deletionRef': ref,
        'stampMs': DateTime.now().millisecondsSinceEpoch,
      },
    }, SetOptions(merge: true));
    _uid = null;
    await _auth.signOut();
    return ref;
  }

  /// Counts one offer view — the web's `countOfferView` verbatim:
  /// a raw event doc in `shops/{uid}/views` (day + weekday-hour
  /// buckets the merchant insights aggregate) plus the lifetime
  /// `views` +1 on the offer doc (the rules allow exactly that
  /// public increment). Fire-and-forget: a failed counter must
  /// never break the visitor's screen.
  void countOfferView(String shopUid, String offerId) {
    if (shopUid.isEmpty || offerId.isEmpty) return;
    final DateTime now = DateTime.now();
    final String day =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    const List<String> weekdays = <String>[
      'Sun',
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
    ];
    final String hour = '${weekdays[now.weekday % 7]}-${now.hour}';
    final FirebaseFirestore db = _firestore;
    unawaited(
      db
          .collection('shops')
          .doc(shopUid)
          .collection('views')
          .add(<String, dynamic>{
            'offerId': offerId,
            'day': day,
            'hour': hour,
            'at': FieldValue.serverTimestamp(),
          })
          .then((_) {})
          .catchError((Object _) {}),
    );
    unawaited(
      db
          .collection('shops')
          .doc(shopUid)
          .collection('offers')
          .doc(offerId)
          .update(<String, dynamic>{'views': FieldValue.increment(1)})
          .then((_) {})
          .catchError((Object _) {}),
    );
  }

  /// Live reviews for a shop (public), plus average and count.
  Stream<({List<ReviewRecord> reviews, int count, double average})>
  watchShopReviews(String shopUid) {
    return _firestore
        .collection('shops')
        .doc(shopUid)
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
          final List<ReviewRecord> reviews = snap.docs
              .map(
                (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                    ReviewRecord.fromDoc(doc.id, doc.data()),
              )
              .toList();
          final int count = reviews.length;
          final double average = count == 0
              ? 0
              : reviews.fold<double>(
                      0,
                      (double sum, ReviewRecord r) => sum + r.rating,
                    ) /
                    count;
          return (reviews: reviews, count: count, average: average);
        });
  }

  /// Writes (or replaces) the signed-in user's review for one offer —
  /// mirror of the web's `saveReview`, with the same deterministic
  /// `{offerId}_{customerUid}` doc id and allowed keys.
  Future<void> saveReview({
    required String shopUid,
    required String offerId,
    required int rating,
    int? offerRating,
    String comment = '',
    String? customerName,
  }) async {
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('Sign in to leave a review.');
    if (shopUid.isEmpty || offerId.isEmpty) {
      throw StateError('This offer cannot be reviewed.');
    }
    final Map<String, dynamic> body = <String, dynamic>{
      'customerUid': uid,
      'shopUid': shopUid,
      'offerId': offerId,
      'rating': rating.clamp(1, 5),
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (offerRating != null) body['offerRating'] = offerRating.clamp(1, 5);
    final String trimmed = comment.trim();
    if (trimmed.isNotEmpty) body['comment'] = trimmed;
    // Never send a phone number as a display name.
    final String? name = customerName?.trim();
    if (name != null && name.isNotEmpty && !name.contains(RegExp(r'\d'))) {
      body['customerName'] = name.length > 80 ? name.substring(0, 80) : name;
    }
    await _firestore
        .collection('shops')
        .doc(shopUid)
        .collection('reviews')
        .doc('${offerId}_$uid')
        .set(body, SetOptions(merge: true));
  }

  /// Live inbox for the signed-in user, newest first, capped at 50
  /// (the web's `watchCustomerNotifications`). Empty while a guest
  /// (anonymous) or on error — an inbox only exists behind an account.
  Stream<List<CustomerNotification>> watchCustomerNotifications() async* {
    try {
      await for (final User? u in _auth.authStateChanges()) {
        if (u == null || u.isAnonymous) {
          yield <CustomerNotification>[];
          continue;
        }
        _uid = u.uid;
        yield* _firestore
            .collection('customerNotifications')
            .doc(u.uid)
            .collection('items')
            .orderBy('at', descending: true)
            .limit(50)
            .snapshots()
            .map(
              (QuerySnapshot<Map<String, dynamic>> snap) => snap.docs
                  .map(
                    (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
                        CustomerNotification.fromDoc(doc.id, doc.data()),
                  )
                  .toList(),
            );
      }
    } catch (_) {
      yield <CustomerNotification>[];
    }
  }

  /// Live unread count for the bell badge (the web's
  /// `watchCustomerNotificationsUnread`).
  Stream<int> watchUnreadNotificationCount() =>
      watchCustomerNotifications().map(
        (List<CustomerNotification> items) =>
            items.where((CustomerNotification n) => !n.read).length,
      );

  /// Marks inbox items read — the only write the rules allow on
  /// `customerNotifications` items (`read` diff only), batched like
  /// the web's `markCustomerNotificationsRead`.
  Future<void> markCustomerNotificationsRead(List<String> ids) async {
    if (ids.isEmpty) return;
    final String? uid = _auth.currentUser?.uid ?? _uid;
    if (uid == null) throw StateError('No signed-in user to update.');
    final WriteBatch batch = _firestore.batch();
    for (final String id in ids) {
      batch.update(
        _firestore
            .collection('customerNotifications')
            .doc(uid)
            .collection('items')
            .doc(id),
        <String, dynamic>{'read': true},
      );
    }
    await batch.commit();
  }

  Future<void> signOut() async {
    try {
      await _auth.signOut();
      _uid = null;
    } catch (_) {}
  }
}

/// True when a stream controller is still open (used by watchSaved).
bool mountedAlive(StreamController<dynamic> c) => !c.isClosed;
