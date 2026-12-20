import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../data/repository.dart';

@pragma('vm:entry-point')
Future<void> pokamFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    debugPrint('[PokamPush] Background message received: ${message.messageId}');
  } catch (e) {
    debugPrint('[PokamPush] Background init failed: $e');
  }
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _initialized = false;
  String? _registeredToken;
  String? _registeredUserId;
  bool _binding = false;
  StreamSubscription<String>? _refreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;

  String get _platform {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  }

  String _mask(String token) =>
      token.length <= 8 ? '***' : '...${token.substring(token.length - 6)} (len=${token.length})';

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      debugPrint('[PokamPush] Skipping init on unsupported platform.');
      return;
    }
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(pokamFirebaseBackgroundHandler);
      _initialized = true;
      debugPrint('[PokamPush] Firebase initialized successfully.');
    } catch (e) {
      debugPrint('[PokamPush] Firebase initialization failed: $e');
    }
  }

  Future<void> _saveToken(PokamRepository repo, String token) async {
    final uid = repo.userId;
    if (!repo.signedIn || uid.isEmpty || token.length < 10) return;
    if (token == _registeredToken && uid == _registeredUserId) return;

    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        debugPrint(
          '[PokamPush] Calling register_device_token (attempt $attempt, platform=$_platform, token=${_mask(token)})',
        );
        await repo.run('register_device_token', {
          'token': token,
          'platform': _platform,
        });
        _registeredToken = token;
        _registeredUserId = uid;
        debugPrint('[PokamPush] Device token registered in Supabase.');
        return;
      } catch (e) {
        debugPrint('[PokamPush] register_device_token failed (attempt $attempt): $e');
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
    }
  }

  Future<void> bind({
    required PokamRepository repo,
    required void Function(String title, String body, String? planId)
        onForeground,
    required void Function(String? planId) onOpenPlan,
  }) async {
    if (repo.demo || !repo.signedIn || _binding) return;
    if (!_initialized) {
      await initialize();
      if (!_initialized) return;
    }

    _binding = true;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint(
        '[PokamPush] Permission status: ${settings.authorizationStatus.name}',
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      // Use FCM registration token API (not FID register()/onRegistered).
      // firebase_messaging 17.x defaults firebase_messaging_installation_id_enabled
      // to false, so register() fails silently and returns a FID rather than the
      // FCM registration token expected by messages:send {"message":{"token":...}}.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null && token.length >= 10) {
        debugPrint('[PokamPush] Retrieved FCM token: ${_mask(token)}');
        await _saveToken(repo, token);
      } else {
        debugPrint('[PokamPush] getToken() returned empty/null token.');
      }

      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = messaging.onTokenRefresh.listen((freshToken) async {
        debugPrint('[PokamPush] FCM token refreshed: ${_mask(freshToken)}');
        await _saveToken(repo, freshToken);
      });

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        final notif = message.notification;
        final title = notif?.title ?? 'Pokam';
        final body = notif?.body ?? '';
        final rawPid = message.data['plan_id']?.toString();
        debugPrint('[PokamPush] Foreground message received: $title');
        onForeground(
          title,
          body,
          (rawPid != null && rawPid.isNotEmpty) ? rawPid : null,
        );
      });

      await _openedSub?.cancel();
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final rawPid = message.data['plan_id']?.toString();
        debugPrint('[PokamPush] Notification opened from background.');
        onOpenPlan((rawPid != null && rawPid.isNotEmpty) ? rawPid : null);
      });

      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        final rawPid = initial.data['plan_id']?.toString();
        debugPrint('[PokamPush] Notification opened from terminated state.');
        onOpenPlan((rawPid != null && rawPid.isNotEmpty) ? rawPid : null);
      }
    } catch (e) {
      debugPrint('[PokamPush] bind() error: $e');
    } finally {
      _binding = false;
    }
  }

  Future<void> revoke(PokamRepository repo) async {
    final token = _registeredToken;
    _registeredToken = null;
    _registeredUserId = null;
    await _refreshSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    if (token != null && !repo.demo && repo.signedIn) {
      try {
        debugPrint('[PokamPush] Revoking device token on sign-out.');
        await repo.run('revoke_device_token', {'token': token});
      } catch (e) {
        debugPrint('[PokamPush] revoke_device_token failed: $e');
      }
    }
  }
}
