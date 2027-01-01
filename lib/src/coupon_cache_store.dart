import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data_service.dart';

/// Last server snapshot of a coupon pass, kept on-device so the pass
/// can still be shown offline ("QR shown from last check at … —
/// staff will verify it when they scan"). The cached doc is only a
/// display fallback: validity is always decided server-side from
/// `coupons/{code}` when the shop scans.

const String _kPrefix = 'nz.coupon_cache.';

class CachedCoupon {
  const CachedCoupon({required this.record, required this.checkedAt});

  final CouponRecord record;
  final DateTime checkedAt;
}

Future<void> cacheCouponRecord(CouponRecord record) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_kPrefix${record.code}',
      jsonEncode(<String, dynamic>{
        'checkedAt': DateTime.now().millisecondsSinceEpoch,
        'data': record.toJson(),
      }),
    );
  } catch (_) {}
}

Future<CachedCoupon?> loadCachedCoupon(String code) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString('$_kPrefix$code');
    if (raw == null) return null;
    final dynamic decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return null;
    final dynamic data = decoded['data'];
    if (data is! Map<String, dynamic>) return null;
    return CachedCoupon(
      record: CouponRecord.fromDoc(code, data),
      checkedAt: DateTime.fromMillisecondsSinceEpoch(
        (decoded['checkedAt'] as num?)?.toInt() ?? 0,
      ),
    );
  } catch (_) {
    return null;
  }
}
