// lib/services/notification_service.dart
//
// Handles ALL notification concerns:
//   1. Firebase Cloud Messaging (FCM) — push from backend
//   2. RTDB local notifications — shown when RTDB data changes in foreground/background
//
// Navigation contract (shared by both sources):
//   • FCM tap   → navigates to /feed, highlights card by (id, type)
//   • RTDB tap  → navigates to /feed, highlights card by (id, type), cancels tray notif
//
// Payload formats:
//   FCM  → query-string  "id=xxx&type=announcement"   (existing, unchanged)
//   RTDB → JSON string   {"source":"rtdb_announcement","id":"xxx","notifId":12345}

import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/notification_provider.dart';
import 'api_service.dart';

/// Top-level FCM background handler — must be a top-level function.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('FB - FCM background: ${message.messageId}');
  try {
    await NotificationService.instance.showBackgroundMessage(message);
  } catch (e) {
    debugPrint('[ FB - FCM] Background notification handling failed: $e');
  }
}

/// Top-level local notification background tap handler.
/// Must be a top-level function (not a static class method) per
/// flutter_local_notifications requirements.
@pragma('vm:entry-point')
void onLocalNotifTapBackground(NotificationResponse response) {
  // Background isolate — cannot access NotificationService instance.
  // Navigation is handled by getNotificationAppLaunchDetails() on next foreground.
}

class NotificationService {
  static final NotificationService instance = NotificationService._();
  factory NotificationService() => instance;
  NotificationService._();

  /// Attach to MaterialApp.navigatorKey so notification taps can push routes.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const _channelId = 'suraksha_alerts_v2';
  static const _channelName = 'Suraksha Alerts';
  static const _channelDesc = 'Live railway alerts and announcements';

  static const _buzzerSound = RawResourceAndroidNotificationSound('buzzer');

  final _localNotif = FlutterLocalNotificationsPlugin();

  // Pending highlight — stored when the app wasn't ready at tap time
  String? _pendingId;
  String? _pendingType;

  bool _initialized = false;
  ApiService? _registrationApi;
  String? _registrationAuthToken;
  String? _registrationUserId;
  String? _registrationMobile;
  String? _registeredToken;

  // ── Public init ────────────────────────────────────────────────────────────

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    debugPrint('FB ──────────────────────────────────────────────');
    debugPrint('[ FB - NOTIF 1/8] NotificationService.initialize() started');

    // Android 13+ permission request
    debugPrint('[ FB - NOTIF 2/8] Requesting FCM notification permission ...');
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint(
        '[ FB - NOTIF 2/8] ✓ FCM permission: ${settings.authorizationStatus.name}');

    // Init flutter_local_notifications FIRST so resolvePlatformSpecificImplementation
    // returns a non-null plugin instance when we create the channel below.
    debugPrint(
        '[ FB - NOTIF 3/8] Initializing flutter_local_notifications ...');
    await _localNotif.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _onLocalNotifTap,
      onDidReceiveBackgroundNotificationResponse: onLocalNotifTapBackground,
    );
    debugPrint('[ FB - NOTIF 3/8] ✓ Local notifications ready');

    // Create channels AFTER initialize — plugin is non-null now, channel is registered.
    debugPrint('[ FB - NOTIF 4/8] Creating Android notification channels ...');
    await _createAndroidChannels();
    debugPrint(
        '[ FB - NOTIF 4/8] ✓ Channels created: $_channelId, suraksha_tracking_channel');

    // Show FCM alerts even in foreground
    debugPrint(
        '[ FB - NOTIF 5/8] Setting FCM foreground presentation options ...');
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('[ FB - NOTIF 5/8] ✓ FCM foreground alerts enabled');

    // Foreground FCM → show via local_notifications + highlight card
    debugPrint(
        '[ FB - NOTIF 6/8] Attaching FCM listeners (foreground + tap) ...');
    FirebaseMessaging.onMessage.listen((msg) {
      debugPrint(
          '[ FB - FCM] Foreground message received — id: ${msg.messageId}, title: ${msg.notification?.title}');
      _onFcmForeground(msg);
    });

    // Background → foreground: user tapped FCM notification
    FirebaseMessaging.onMessageOpenedApp.listen((msg) {
      debugPrint(
          '[ FB - FCM] App opened from background via notification tap — id: ${msg.messageId}');
      _onFcmTap(msg);
    });

    // Terminated state: app opened by tapping FCM notification
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      debugPrint(
          '[ FB - FCM] App launched from TERMINATED state via FCM tap — id: ${initial.messageId}');
      Future.delayed(const Duration(milliseconds: 800), () {
        _onFcmTap(initial);
      });
    } else {
      debugPrint(
          '[ FB - FCM] No FCM launch message (app not opened via notification)');
    }
    debugPrint('[ FB - NOTIF 6/8] ✓ FCM listeners attached');

    // Terminated state: app opened by tapping a LOCAL notification
    debugPrint(
        '[ FB - NOTIF 7/8] Checking local notification launch details ...');
    final launchDetails = await _localNotif.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      debugPrint(
          '[ FB - LOCAL NOTIF] App launched from TERMINATED state via local notification tap');
      debugPrint(
          '[ FB - LOCAL NOTIF] Payload: ${launchDetails!.notificationResponse?.payload}');
      final response = launchDetails.notificationResponse;
      if (response != null) {
        Future.delayed(const Duration(milliseconds: 800), () {
          _onLocalNotifTap(response);
        });
      }
    } else {
      debugPrint('[ FB - NOTIF 7/8] No local notification launch detected');
    }

    debugPrint('[ FB - NOTIF 8/8] Fetching FCM device token ...');
    final token = await FirebaseMessaging.instance.getToken();
    debugPrint('[ FB - NOTIF 8/8] ✓ FCM token: ${token ?? 'unavailable'}');

    FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      debugPrint('[ FB - FCM] Token refreshed: $t');
      _registerToken(t);
    });

    debugPrint('[ FB - NOTIF] ✓ NotificationService fully initialized');
    debugPrint('──────────────────────────────────────────────');
  }

  void configureDeviceRegistration({
    required ApiService api,
    String? authToken,
    String? userId,
    String? mobile,
  }) {
    _registrationApi = api;
    _registrationAuthToken = authToken;
    _registrationUserId = userId;
    _registrationMobile = mobile;
    FirebaseMessaging.instance.getToken().then((token) {
      if (token != null) _registerToken(token);
    }).catchError((Object e) {
      debugPrint('[ FB - FCM] Failed to get token for registration: $e');
    });
  }

  Future<void> _registerToken(String token) async {
    if (_registeredToken == token) return;
    final api = _registrationApi;
    if (api == null) return;

    try {
      await api.registerFcmDevice(
        fcmToken: token,
        authToken: _registrationAuthToken,
        userId: _registrationUserId,
        mobile: _registrationMobile,
      );
      _registeredToken = token;
      debugPrint('[ FB - FCM] ✓ Device token registered with backend');
    } catch (e) {
      debugPrint('[ FB - FCM] ✗ Device token registration failed: $e');
    }
  }

  Future<void> unregisterConfiguredDevice() async {
    final token = await FirebaseMessaging.instance.getToken();
    final api = _registrationApi;
    if (token == null || api == null) return;

    try {
      await api.unregisterFcmDevice(
        fcmToken: token,
        authToken: _registrationAuthToken,
        userId: _registrationUserId,
        mobile: _registrationMobile,
      );
      _registeredToken = null;
      debugPrint('[ FB - FCM] ✓ Device token unregistered from backend');
    } catch (e) {
      debugPrint('[ FB - FCM] ✗ Device token unregister failed: $e');
    }
  }

  Future<void> showBackgroundMessage(RemoteMessage message) async {
    if (message.notification != null) return;

    await _localNotif.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    await _createAndroidChannels();

    final title = message.data['title']?.toString() ?? 'Suraksha Alert';
    final body = message.data['body']?.toString() ??
        message.data['message']?.toString() ??
        '';
    await _localNotif.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          styleInformation: BigTextStyleInformation(body),
          enableVibration: true,
          playSound: true,
        ),
      ),
      payload: _encodeQueryPayload(message.data),
    );
  }

  // ── Android notification channels ──────────────────────────────────────────

  Future<void> _createAndroidChannels() async {
    final plugin = _localNotif.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    if (plugin == null) {
      debugPrint(
          '[ FB - NOTIF] ✗ Android plugin is null — channels NOT created (non-Android platform or init not complete)');
      return;
    }
    debugPrint('[ FB - NOTIF] Android plugin resolved — creating channels ...');

    // Fresh channel ID (suraksha_alerts_v2) — never existed on any device,
    // so it is always created for the first time with the buzzer sound locked in.
    await plugin.createNotificationChannel(const AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.high,
      playSound: true,
      sound: _buzzerSound,
      enableVibration: true,
      showBadge: true,
    ));
    debugPrint('[ FB - NOTIF] ✓ Channel created: $_channelId (buzzer sound)');

    // Silent persistent channel for the location foreground service
    await plugin.createNotificationChannel(const AndroidNotificationChannel(
      'suraksha_tracking_channel',
      'Location Tracking',
      description: 'Keeps Suraksha location tracking active',
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    ));
    debugPrint(
        '[ FB - NOTIF] ✓ Channel created: suraksha_tracking_channel (low importance)');
  }

  // ── FCM handlers (foreground + tap) ───────────────────────────────────────

  void _onFcmForeground(RemoteMessage message) {
    final n = message.notification;
    final title =
        n?.title ?? message.data['title']?.toString() ?? 'Suraksha Alert';
    final body = n?.body ??
        message.data['body']?.toString() ??
        message.data['message']?.toString() ??
        '';

    debugPrint('[ FB - FCM] Showing foreground local notification:');
    debugPrint('  title   : $title');
    debugPrint('  body    : $body');
    debugPrint('  data    : ${message.data}');
    debugPrint('  notifId : ${message.hashCode}');

    _localNotif.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          styleInformation: BigTextStyleInformation(body),
          enableVibration: true,
          playSound: true,
        ),
      ),
      payload: _encodeQueryPayload(message.data),
    );
    _applyHighlight(message.data);
  }

  void _onFcmTap(RemoteMessage message) {
    debugPrint('[ FB - FCM] Notification tapped — navigating to /feed');
    debugPrint('  data: ${message.data}');
    _navigateToFeedAndHighlight(message.data);
  }

  // ── Local notification tap handlers ───────────────────────────────────────

  // Called in main isolate (foreground / background tap)
  void _onLocalNotifTap(NotificationResponse response) {
    debugPrint('[ FB - LOCAL NOTIF] Tapped — payload: ${response.payload}');
    _routePayload(response.payload);
  }

  void _routePayload(String? payload) {
    if (payload == null || payload.isEmpty) {
      debugPrint('[ FB - NOTIF] _routePayload: empty payload — ignored');
      return;
    }
    if (payload.startsWith('{')) {
      debugPrint('[ FB - NOTIF] _routePayload: detected RTDB JSON payload');
      _handleRtdbTap(payload);
    } else {
      debugPrint(
          '[ FB - NOTIF] _routePayload: detected FCM query-string payload');
      _navigateToFeedAndHighlight(Uri.splitQueryString(payload));
    }
  }

  // ── RTDB notification tap ──────────────────────────────────────────────────

  void _handleRtdbTap(String jsonPayload) {
    try {
      final decoded = jsonDecode(jsonPayload) as Map<String, dynamic>;
      final source = decoded['source'] as String?;
      final id = decoded['id'] as String?;
      final notifId = decoded['notifId'] as int?;

      debugPrint('[ FB - RTDB TAP] source=$source  id=$id  notifId=$notifId');

      if (source == null || id == null) {
        debugPrint('[ FB - RTDB TAP] Missing source or id — ignored');
        return;
      }

      // Remove from notification tray immediately
      if (notifId != null) {
        debugPrint('[ FB - RTDB TAP] Cancelling tray notification $notifId');
        _localNotif.cancel(notifId);
      }

      final type = source == 'rtdb_announcement' ? 'announcement' : 'alert';
      debugPrint('[ FB - RTDB TAP] Routing to /feed — type=$type  id=$id');
      _navigateToFeedAndHighlight({'id': id, 'type': type});
    } catch (e) {
      debugPrint('[ FB - RTDB TAP] Parse error: $e');
    }
  }

  // ── Core navigation + highlight ────────────────────────────────────────────

  void _navigateToFeedAndHighlight(Map<String, dynamic> data) {
    debugPrint('[ FB - NAV] _navigateToFeedAndHighlight data=$data');
    final context = navigatorKey.currentContext;
    if (context == null) {
      debugPrint(
          '[ FB - NAV] No navigator context — storing pending highlight');
      _storePending(data);
      return;
    }
    try {
      if (!context.read<AuthProvider>().isLoggedIn) {
        debugPrint(
            '[ FB - NAV] User not logged in — storing pending highlight');
        _storePending(data);
        return;
      }
    } catch (_) {
      debugPrint(
          '[ FB - NAV] AuthProvider read failed — storing pending highlight');
      _storePending(data);
      return;
    }

    // Store as pending — FeedScreen will refresh REST APIs then consume this
    // so the card exists in the list before the glow fires.
    _storePending(data);

    debugPrint(
        '[ FB - NAV] Pushing /feed and clearing stack (highlight pending — FeedScreen will consume after fetch)');
    navigatorKey.currentState
        ?.pushNamedAndRemoveUntil('/feed', (route) => false);
  }

  void _applyHighlight(Map<String, dynamic> data) {
    final id = data['id'] as String?;
    final type = data['type'] as String?;
    debugPrint('[ FB - HIGHLIGHT] applyHighlight id=$id  type=$type');
    if (id == null || id.isEmpty || type == null || type.isEmpty) {
      debugPrint('[ FB - HIGHLIGHT] Missing id or type — skipping');
      return;
    }

    final context = navigatorKey.currentContext;
    if (context == null) {
      debugPrint('[ FB - HIGHLIGHT] No context — storing pending');
      _storePending(data);
      return;
    }
    try {
      debugPrint('[ FB - HIGHLIGHT] ✓ Calling highlightCard($id, $type)');
      context.read<NotificationProvider>().highlightCard(id, type);
    } catch (_) {
      debugPrint(
          '[ FB - HIGHLIGHT] NotificationProvider unavailable — storing pending');
      _storePending(data);
    }
  }

  void _storePending(Map<String, dynamic> data) {
    _pendingId = data['id'] as String?;
    _pendingType = data['type'] as String?;
    debugPrint(
        '[ FB - PENDING] Stored pending highlight: id=$_pendingId  type=$_pendingType');
  }

  /// FeedScreen calls this in its first post-frame callback so any highlight
  /// that arrived before the screen was ready (terminated-state launch) is applied.
  void consumePendingHighlight(NotificationProvider provider) {
    if (_pendingId != null && _pendingType != null) {
      debugPrint(
          '[ FB - PENDING] Consuming pending highlight: id=$_pendingId  type=$_pendingType');
      provider.highlightCard(_pendingId!, _pendingType!);
      _pendingId = null;
      _pendingType = null;
    } else {
      debugPrint('[ FB - PENDING] No pending highlight to consume');
    }
  }

  // ── RTDB local notification display ───────────────────────────────────────

  /// Show a local notification for a new/updated announcement from RTDB.
  /// Also highlights the card immediately if the app is in the foreground.
  Future<void> showRtdbAnnouncement({
    required String id,
    required String title,
    required String body,
  }) async {
    final notifId = id.hashCode.abs() % 90000 + 10000; // 10000–99999
    debugPrint('[ FB - RTDB NOTIF] showRtdbAnnouncement:');
    debugPrint('  id      : $id');
    debugPrint('  notifId : $notifId');
    debugPrint('  title   : $title');
    debugPrint('  body    : $body');
    try {
      await _localNotif.show(
        notifId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
            largeIcon:
                const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
            styleInformation: BigTextStyleInformation(body),
            enableVibration: true,
            playSound: true,
          ),
        ),
        payload: jsonEncode({
          'source': 'rtdb_announcement',
          'id': id,
          'notifId': notifId,
        }),
      );
      debugPrint(
          '[ FB - RTDB NOTIF] ✓ Announcement notification shown: notifId=$notifId');
    } catch (e) {
      debugPrint(
          '[ FB - RTDB NOTIF] ✗ Failed to show announcement notification: $e');
    }
    // Highlight card immediately — no tap required when app is open
    _applyHighlight({'id': id, 'type': 'announcement'});
  }

  /// Show a local notification for a new/updated congestion alert from RTDB.
  /// Also highlights the card immediately if the app is in the foreground.
  Future<void> showRtdbCongestion({
    required String id,
    required String title,
    required String body,
  }) async {
    const notifId = 88888; // single object — fixed ID so it replaces itself
    debugPrint('[ FB - RTDB NOTIF] showRtdbCongestion:');
    debugPrint('  id      : $id');
    debugPrint('  notifId : $notifId');
    debugPrint('  title   : $title');
    debugPrint('  body    : $body');
    try {
      await _localNotif.show(
        notifId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
            largeIcon:
                const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
            styleInformation: BigTextStyleInformation(body),
            enableVibration: true,
            playSound: true,
          ),
        ),
        payload: jsonEncode({
          'source': 'rtdb_congestion',
          'id': id,
          'notifId': notifId,
        }),
      );
      debugPrint(
          '[ FB - RTDB NOTIF] ✓ Congestion notification shown: notifId=$notifId');
    } catch (e) {
      debugPrint(
          '[ FB - RTDB NOTIF] ✗ Failed to show congestion notification: $e');
    }
    // Highlight card immediately — no tap required when app is open
    _applyHighlight({'id': id, 'type': 'alert'});
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Encodes FCM data map as a URL query string for the local notification payload.
  String _encodeQueryPayload(Map<String, dynamic> data) {
    return data.entries
        .map((e) =>
            '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value.toString())}')
        .join('&');
  }
}
