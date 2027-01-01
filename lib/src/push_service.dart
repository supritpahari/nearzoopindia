import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'analytics.dart';

/// Push delivery — the app side of the web's fan-out
/// (`api/notify-followers.js` + the admin broadcast sender):
///
/// - Token registry: `fcmTokens/{uid}/tokens/{token}` with
///   `{token, platform, createdAt, updatedAt}` (the server reads
///   tokens by doc id for multicast and prunes dead ones, so any
///   extra fields must stay harmless — they are).
/// - Background/terminated: messages carry a `notification`
///   payload from the server, so the OS shows them automatically;
///   the background handler below only keeps Firebase warm.
/// - Foreground: a snack (the inbox stream updates the bell live)
///   with the same title/body.
/// - Taps: the server's `data` (`type`, `shopUid`, `offerId`,
///   `url`) opens the notifications inbox, where items resolve
///   their offers; the tap is logged for funnel analytics.

/// Pure token-doc builder (unit-tested).
Map<String, dynamic> pushTokenDocFields(String token, String platform) {
  return <String, dynamic>{
    'token': token,
    'platform': platform,
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };
}

String pushPlatformLabel() {
  if (kIsWeb) return 'web';
  if (Platform.isAndroid) return 'android';
  if (Platform.isIOS) return 'ios';
  return Platform.operatingSystem.toLowerCase();
}

/// Background entry point — must stay a top-level function.
/// Messages with a `notification` payload are displayed by the OS;
/// this only ensures Firebase is initialised for data handling.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    try {
      await Firebase.initializeApp();
    } catch (_) {}
  }
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  FirebaseMessaging? _messaging;
  String? _currentToken;
  StreamSubscription<String>? _refreshSub;

  /// Wires FCM: permission, foreground snackbar, tap deep-links.
  /// [navigatorKey] is the app's root navigator — taps push the
  /// inbox through it. Safe to call once from main().
  Future<void> init({
    required GlobalKey<NavigatorState> navigatorKey,
    required Future<void> Function() onNotificationTap,
  }) async {
    try {
      _messaging = FirebaseMessaging.instance;
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      // Android 13+ runtime permission (also iOS prompt).
      await _messaging?.requestPermission();
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        track('notification_received_foreground', <String, Object?>{
          'type': message.data['type'] ?? 'unknown',
        });
        final BuildContext? context = navigatorKey.currentContext;
        if (context == null) return;
        final String title = message.notification?.title ?? 'NearZoop';
        final String body = message.notification?.body ?? '';
        // ignore: use_build_context_synchronously
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(body.isEmpty ? title : '$title — $body'),
            backgroundColor: const Color(0xFF1B1A17),
            action: SnackBarAction(label: 'Open', onPressed: onNotificationTap),
          ),
        );
      });
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        track('notification_tapped', <String, Object?>{
          'type': message.data['type'] ?? 'unknown',
          'has_offer': message.data.containsKey('offerId') ? 1 : 0,
        });
        unawaited(onNotificationTap());
      });
      final RemoteMessage? initial = await _messaging?.getInitialMessage();
      if (initial != null) {
        track('notification_tapped', <String, Object?>{
          'type': initial.data['type'] ?? 'unknown',
          'terminated': 1,
        });
        unawaited(onNotificationTap());
      }
    } catch (_) {
      // Push must never break startup.
    }
  }

  /// Registers this device's token for [uid] (signed-in users
  /// only; guests have no inbox to deliver to). Idempotent.
  Future<void> registerForUser(String? uid) async {
    final FirebaseMessaging? messaging = _messaging;
    if (messaging == null) return;
    if (uid == null || uid.isEmpty) {
      _refreshSub?.cancel();
      _refreshSub = null;
      return;
    }
    try {
      // The server multicasts by registration token; the FID from
      // onRegistered is a different identifier and can't be used
      // as a send target.
      // ignore: deprecated_member_use
      final String? token = await messaging.getToken();
      if (token != null) await _writeToken(uid, token);
      _refreshSub?.cancel();
      // ignore: deprecated_member_use — see getToken note above.
      _refreshSub = messaging.onTokenRefresh.listen((String fresh) async {
        final String? old = _currentToken;
        await _writeToken(uid, fresh);
        if (old != null && old != fresh) {
          await _deleteToken(uid, old);
        }
      }, onError: (Object _) {});
    } catch (_) {}
  }

  Future<void> _writeToken(String uid, String token) async {
    _currentToken = token;
    try {
      await FirebaseFirestore.instance
          .collection('fcmTokens')
          .doc(uid)
          .collection('tokens')
          .doc(token)
          .set(
            pushTokenDocFields(token, pushPlatformLabel()),
            SetOptions(merge: true),
          );
    } catch (_) {}
  }

  Future<void> _deleteToken(String uid, String token) async {
    try {
      await FirebaseFirestore.instance
          .collection('fcmTokens')
          .doc(uid)
          .collection('tokens')
          .doc(token)
          .delete();
    } catch (_) {}
  }

  /// Removes this device's token on sign-out so the next account
  /// on the same phone doesn't inherit push delivery.
  Future<void> unregisterForUser(String? uid) async {
    if (uid == null || uid.isEmpty) return;
    final String? token = _currentToken;
    if (token != null) await _deleteToken(uid, token);
    _currentToken = null;
    _refreshSub?.cancel();
    _refreshSub = null;
  }
}
