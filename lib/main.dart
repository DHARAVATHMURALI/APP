import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/announcement_provider.dart';
import 'providers/alert_provider.dart';
import 'providers/audio_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/bluetooth_provider.dart';
import 'providers/location_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/settings_provider.dart';
import 'services/notification_service.dart';
import 'services/tracking_service.dart';
import 'screens/account_screen.dart';
import 'screens/feed_screen.dart';
import 'screens/login_screen.dart';
import 'screens/my_space_screen.dart';
import 'screens/otp_screen.dart';
import 'screens/platform_settings_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/speaker_setup_screen.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

void main() async {
  debugPrint('══════════════════════════════════════════════');
  debugPrint('APP START — Suraksha Voice');
  debugPrint('══════════════════════════════════════════════');

  debugPrint('[ FB - INIT 1/5] WidgetsFlutterBinding.ensureInitialized()');
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint('[ FB - INIT 1/5] ✓ Flutter binding ready');

  debugPrint('[ FB - INIT 2/5] Firebase.initializeApp() ...');
  await Firebase.initializeApp();
  debugPrint('[ FB - INIT 2/5] ✓ Firebase initialized');

  debugPrint('[ FB - INIT 3/5] Registering FCM background handler');
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  debugPrint('[ FB - INIT 3/5] ✓ FCM background handler registered');

  debugPrint('[ FB - INIT 4/5] TrackingService.initialize() ...');
  await TrackingService.initialize();
  debugPrint('[ FB - INIT 4/5] ✓ TrackingService ready');

  debugPrint('[ FB - INIT 5/5] AudioPlayer global context setup ...');
  AudioPlayer.global.setAudioContext(
    const AudioContext(
      android: AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: true,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.gain,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: [
          AVAudioSessionOptions.defaultToSpeaker,
          AVAudioSessionOptions.allowBluetooth,
          AVAudioSessionOptions.allowBluetoothA2DP,
        ],
      ),
    ),
  );
  debugPrint('[ FB - INIT 5/5] ✓ AudioPlayer context set');

  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: AppColors.darkBackground,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.darkBackground,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  debugPrint('[ FB - APP] runApp() — building widget tree');
  runApp(const SurakshaVoiceApp());
  debugPrint('[ FB - APP] ✓ runApp() returned — first frame scheduled');

  // NotificationService.initialize() must run AFTER runApp so that:
  //   • The Flutter plugin registry is fully set up (needed for permission dialog)
  //   • POST_NOTIFICATIONS dialog appears with proper UI context
  // RTDB listeners are NOT started here — FeedScreen starts them after login.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    debugPrint('[ FB - APP] First frame rendered — starting NotificationService');
    NotificationService.instance.initialize();
  });
}

class SurakshaVoiceApp extends StatelessWidget {
  const SurakshaVoiceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => AnnouncementProvider()),
        ChangeNotifierProvider(create: (_) => AlertProvider()),
        ChangeNotifierProvider(create: (_) => AudioProvider()),
        ChangeNotifierProvider(create: (_) => BluetoothProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(
          create: (ctx) => LocationProvider(
            authProvider: ctx.read<AuthProvider>(),
            settingsProvider: ctx.read<SettingsProvider>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'SurakshaAI Voice',
        theme: AppTheme.dark,
        debugShowCheckedModeBanner: false,
        navigatorKey: NotificationService.navigatorKey,
        initialRoute: '/',
        routes: {
          '/':              (context) => const SplashScreen(),
          '/login':         (context) => const LoginScreen(),
          '/otp':           (context) => const OtpScreen(),
          '/feed':          (context) => const FeedScreen(),
          '/my-space':      (context) => const MySpaceScreen(),
          '/search':        (context) => const SearchScreen(),
          '/settings':      (context) => const SettingsScreen(),
          '/platform-settings': (context) => const PlatformSettingsScreen(),
          '/account':       (context) => const AccountScreen(),
          '/speaker-setup': (context) => const SpeakerSetupScreen(),
        },
      ),
    );
  }
}
