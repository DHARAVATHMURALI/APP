import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/announcement_provider.dart';
import 'providers/alert_provider.dart';
import 'providers/audio_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/bluetooth_provider.dart';
import 'providers/location_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/feed_screen.dart';
import 'screens/login_screen.dart';
import 'screens/otp_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/speaker_setup_screen.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: AppColors.darkBackground,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.darkBackground,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  runApp(const SurakshaVoiceApp());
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
        ChangeNotifierProvider(
          create: (ctx) => LocationProvider(
            authProvider: ctx.read<AuthProvider>(),
            settingsProvider: ctx.read<SettingsProvider>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: 'Suraksha Voice',
        theme: AppTheme.dark,
        debugShowCheckedModeBanner: false,
        initialRoute: '/',
        routes: {
          '/':              (context) => const SplashScreen(),
          '/login':         (context) => const LoginScreen(),
          '/otp':           (context) => const OtpScreen(),
          '/feed':          (context) => const FeedScreen(),
          '/settings':      (context) => const SettingsScreen(),
          '/speaker-setup': (context) => const SpeakerSetupScreen(),
        },
      ),
    );
  }
}
