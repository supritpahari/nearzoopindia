import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';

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
    return ref.getDownloadURL();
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

  Future<void> signOut() async {
    try {
      await _auth.signOut();
      _uid = null;
    } catch (_) {}
  }
}

/// True when a stream controller is still open (used by watchSaved).
bool mountedAlive(StreamController<dynamic> c) => !c.isClosed;
