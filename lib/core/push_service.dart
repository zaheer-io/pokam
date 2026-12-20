import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../data/repository.dart';

@pragma('vm:entry-point')
Future<void> pokamFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Background isolate initialization failed; ignore gracefully.
  }
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _initialized = false;
  String? _registeredToken;
  StreamSubscription<String>? _refreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;

  String get _platform {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  }

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(pokamFirebaseBackgroundHandler);
      _initialized = true;
    } catch (_) {
      // App still operates with the durable in-app inbox when Firebase is unavailable.
    }
  }

  Future<void> bind({
    required PokamRepository repo,
    required void Function(String title, String body, String? planId)
        onForeground,
    required void Function(String? planId) onOpenPlan,
  }) async {
    if (!_initialized || repo.demo || !repo.signedIn) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      await _refreshSub?.cancel();
      _refreshSub = messaging.onRegistered.listen((freshToken) async {
        if (!repo.signedIn || freshToken.length < 10 || freshToken == _registeredToken) {
          return;
        }
        try {
          await repo.run('register_device_token', {
            'token': freshToken,
            'platform': _platform,
          });
          _registeredToken = freshToken;
        } catch (_) {}
      });
      await messaging.register();

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        final notif = message.notification;
        final title = notif?.title ?? 'Pokam';
        final body = notif?.body ?? '';
        final rawPid = message.data['plan_id']?.toString();
        onForeground(
          title,
          body,
          (rawPid != null && rawPid.isNotEmpty) ? rawPid : null,
        );
      });

      await _openedSub?.cancel();
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final rawPid = message.data['plan_id']?.toString();
        onOpenPlan((rawPid != null && rawPid.isNotEmpty) ? rawPid : null);
      });

      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        final rawPid = initial.data['plan_id']?.toString();
        onOpenPlan((rawPid != null && rawPid.isNotEmpty) ? rawPid : null);
      }
    } catch (_) {
      // Push failure never blocks core app usage.
    }
  }

  Future<void> revoke(PokamRepository repo) async {
    final token = _registeredToken;
    _registeredToken = null;
    await _refreshSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    if (token != null && !repo.demo && repo.signedIn) {
      try {
        await repo.run('revoke_device_token', {'token': token});
      } catch (_) {}
    }
  }
}
