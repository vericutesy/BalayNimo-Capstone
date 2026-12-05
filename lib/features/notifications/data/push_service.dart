import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/router/app_router.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// Registers this device for push (FCM) and routes notification taps.
/// Tokens live in `users/{uid}/fcm_tokens/{token}`; Cloud Functions send to them.
class PushService {
  PushService(this._db, this._messaging);
  final FirebaseFirestore _db;
  final FirebaseMessaging _messaging;

  StreamSubscription<String>? _refreshSub;

  Future<void> register(String uid) async {
    final settings = await _messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;

    Future<void> save(String token) => _db
        .collection('users')
        .doc(uid)
        .collection('fcm_tokens')
        .doc(token)
        .set({
      'platform': Platform.isAndroid ? 'android' : 'other',
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final token = await _messaging.getToken();
    if (token != null) await save(token);
    await _refreshSub?.cancel();
    _refreshSub = _messaging.onTokenRefresh.listen(save);
  }

  void dispose() => _refreshSub?.cancel();
}

final pushServiceProvider = Provider<PushService>((ref) {
  final s = PushService(ref.watch(firestoreProvider), FirebaseMessaging.instance);
  ref.onDispose(s.dispose);
  return s;
});

/// Watch once from the signed-in home screen: registers the device and wires
/// "tap a notification -> open its screen".
final pushSetupProvider = FutureProvider.autoDispose<void>((ref) async {
  final uid = ref.watch(currentUserProvider).valueOrNull?.uid;
  if (uid == null) return;
  try {
    await ref.read(pushServiceProvider).register(uid);

    void open(RemoteMessage m) {
      final route = m.data['route'];
      if (route is String && route.startsWith('/')) {
        ref.read(routerProvider).push(route);
      }
    }

    final sub = FirebaseMessaging.onMessageOpenedApp.listen(open);
    ref.onDispose(sub.cancel);
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) open(initial);
  } catch (_) {
    // Push is best-effort: the in-app notification list still works without it.
  }
});
