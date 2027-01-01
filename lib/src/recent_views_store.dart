import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// On-device recently-viewed history (design: "Last 30 days · kept on
/// this phone"). Offer views and shop views are recorded when their
/// detail screens open, newest first, pruned to 30 days on read.

const String kRecentOfferViewsKey = 'nz.recent_offer_views';
const String kRecentShopViewsKey = 'nz.recent_shop_views';
const Duration kRecentRetention = Duration(days: 30);

class RecentOfferView {
  const RecentOfferView({required this.offerId, required this.viewedAt});

  final String offerId;
  final DateTime viewedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': offerId,
    'ts': viewedAt.millisecondsSinceEpoch,
  };

  factory RecentOfferView.fromJson(Map<String, dynamic> json) =>
      RecentOfferView(
        offerId: json['id'] as String,
        viewedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['ts'] as num?)?.toInt() ?? 0,
        ),
      );
}

class RecentShopView {
  const RecentShopView({
    required this.shopName,
    required this.seedOfferId,
    required this.distanceKm,
    required this.viewedAt,
  });

  final String shopName;
  final String seedOfferId;
  final double distanceKm;
  final DateTime viewedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': shopName,
    'seedOfferId': seedOfferId,
    'distanceKm': distanceKm,
    'ts': viewedAt.millisecondsSinceEpoch,
  };

  factory RecentShopView.fromJson(Map<String, dynamic> json) => RecentShopView(
    shopName: json['name'] as String,
    seedOfferId: json['seedOfferId'] as String? ?? '',
    distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
    viewedAt: DateTime.fromMillisecondsSinceEpoch(
      (json['ts'] as num?)?.toInt() ?? 0,
    ),
  );
}

bool _withinRetention(DateTime ts, DateTime now) =>
    now.difference(ts) <= kRecentRetention && !ts.isAfter(now);

Future<List<RecentOfferView>> loadRecentOfferViews() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(kRecentOfferViewsKey);
    if (raw == null) return <RecentOfferView>[];
    final dynamic decoded = jsonDecode(raw);
    if (decoded is! List) return <RecentOfferView>[];
    final DateTime now = DateTime.now();
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(RecentOfferView.fromJson)
        .where((v) => _withinRetention(v.viewedAt, now))
        .toList();
  } catch (_) {
    return <RecentOfferView>[];
  }
}

Future<List<RecentShopView>> loadRecentShopViews() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(kRecentShopViewsKey);
    if (raw == null) return <RecentShopView>[];
    final dynamic decoded = jsonDecode(raw);
    if (decoded is! List) return <RecentShopView>[];
    final DateTime now = DateTime.now();
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(RecentShopView.fromJson)
        .where((v) => _withinRetention(v.viewedAt, now))
        .toList();
  } catch (_) {
    return <RecentShopView>[];
  }
}

Future<void> recordOfferView(String offerId) async {
  if (offerId.isEmpty) return;
  try {
    final List<RecentOfferView> views = await loadRecentOfferViews();
    final RecentOfferView fresh = RecentOfferView(
      offerId: offerId,
      viewedAt: DateTime.now(),
    );
    final List<RecentOfferView> merged = <RecentOfferView>[
      fresh,
      ...views.where((v) => v.offerId != offerId),
    ].take(50).toList();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      kRecentOfferViewsKey,
      jsonEncode(merged.map((v) => v.toJson()).toList()),
    );
  } catch (_) {}
}

Future<void> recordShopView({
  required String shopName,
  required String seedOfferId,
  required double distanceKm,
}) async {
  if (shopName.isEmpty) return;
  try {
    final List<RecentShopView> views = await loadRecentShopViews();
    final RecentShopView fresh = RecentShopView(
      shopName: shopName,
      seedOfferId: seedOfferId,
      distanceKm: distanceKm,
      viewedAt: DateTime.now(),
    );
    final List<RecentShopView> merged = <RecentShopView>[
      fresh,
      ...views.where((v) => v.shopName != shopName),
    ].take(20).toList();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      kRecentShopViewsKey,
      jsonEncode(merged.map((v) => v.toJson()).toList()),
    );
  } catch (_) {}
}

Future<void> clearRecentHistory() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(kRecentOfferViewsKey);
    await prefs.remove(kRecentShopViewsKey);
  } catch (_) {}
}
