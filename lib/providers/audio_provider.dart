// lib/providers/audio_provider.dart
//
// Audio playback wrapper for TrainAnnouncementResponse.
// Tracks: current train, current announcement type, position, duration, state.
// Notifies listeners on every state change — used by FeedScreen for auto-play.

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../models/train_announcement.dart';

enum PlaybackState { idle, loading, playing, paused, ended, error }

class AudioProvider extends ChangeNotifier {
  final AudioPlayer _player = AudioPlayer();

  TrainAnnouncementResponse? _currentTrain;
  AnnouncementType? _currentType;
  String _currentLang = 'eng';
  PlaybackState _state = PlaybackState.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _errorMsg;

  // ── Getters ───────────────────────────────────────────────────────────────

  TrainAnnouncementResponse? get currentTrain => _currentTrain;
  AnnouncementType? get currentType => _currentType;
  String get currentLang => _currentLang;
  PlaybackState get state => _state;
  Duration get position => _position;
  Duration get duration => _duration;
  String? get errorMsg => _errorMsg;

  double get progress {
    if (_duration.inMilliseconds == 0) return 0.0;
    return (_position.inMilliseconds / _duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  bool get isPlaying => _state == PlaybackState.playing;
  bool get isActive => _currentTrain != null && _state != PlaybackState.idle;
  bool get hasEnded => _state == PlaybackState.ended;

  String get positionLabel => _formatDuration(_position);
  String get durationLabel => _formatDuration(_duration);

  bool isCurrentlyPlaying(String trainId, AnnouncementType type) {
    return _currentTrain != null &&
        trainId.isNotEmpty &&
        _currentTrain!.id == trainId &&
        _currentType == type &&
        _state == PlaybackState.playing;
  }

  bool isCurrentTrain(String trainId) =>
      _currentTrain != null &&
      trainId.isNotEmpty &&
      _currentTrain!.id == trainId;

  // ── Constructor ───────────────────────────────────────────────────────────

  AudioProvider() {
    _player.onPlayerStateChanged.listen((playerState) {
      switch (playerState) {
        case PlayerState.playing:
          _state = PlaybackState.playing;
        case PlayerState.paused:
          _state = PlaybackState.paused;
        case PlayerState.stopped:
          _state = PlaybackState.idle;
        case PlayerState.completed:
          _state = PlaybackState.ended;
        case PlayerState.disposed:
          _state = PlaybackState.idle;
      }
      notifyListeners();
    });

    _player.onPositionChanged.listen((pos) {
      _position = pos;
      notifyListeners();
    });

    _player.onDurationChanged.listen((dur) {
      _duration = dur;
      notifyListeners();
    });
  }

  // ── Playback Controls ─────────────────────────────────────────────────────

  /// Play a specific announcement type + language from a train record.
  Future<void> play(
    TrainAnnouncementResponse train,
    AnnouncementType type, {
    String lang = 'eng',
  }) async {
    final content = train.getContent(type, lang: lang);
    if (content == null || content.audioUrl.isEmpty) return;

    _currentTrain = train;
    _currentType = type;
    _currentLang = lang;
    _state = PlaybackState.loading;
    _errorMsg = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();

    try {
      await _player.play(UrlSource(content.audioUrl));
    } catch (e) {
      _state = PlaybackState.error;
      _errorMsg = 'Cannot play audio: ${e.toString()}';
      notifyListeners();
    }
  }

  Future<void> pause() async => _player.pause();

  Future<void> resume() async => _player.resume();

  Future<void> togglePlayPause() async {
    if (_state == PlaybackState.playing) {
      await pause();
    } else {
      await resume();
    }
  }

  Future<void> stop() async {
    await _player.stop();
    _currentTrain = null;
    _currentType = null;
    _currentLang = 'eng';
    _position = Duration.zero;
    _duration = Duration.zero;
    _state = PlaybackState.idle;
    notifyListeners();
  }

  Future<void> replay() async {
    await _player.seek(Duration.zero);
    if (_state != PlaybackState.playing) {
      await _player.resume();
    }
  }

  Future<void> seekTo(double progressValue) async {
    final targetMs = (progressValue * _duration.inMilliseconds).round();
    await _player.seek(Duration(milliseconds: targetMs));
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(1, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }
}
