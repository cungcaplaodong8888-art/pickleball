import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';

// ================================================================
// AppSoundService — Hệ thống âm thanh & rung (Haptic) tối ưu
// ================================================================

enum AppSound {
  // Auth
  loginSuccess,
  loginError,

  // Matches
  matchJoined,
  matchLeft,
  matchCreated,
  matchCompleted,

  // Chat
  messageSent,
  messageReceived,

  // Social
  friendAccepted,
  friendRequest,
  postLiked,
  postUnliked,

  // UI
  notificationPop,
  achievementUnlocked,
  walletDeposit,
  walletError,
  tabSwitch,

  // Revenue
  newOrder, // 🔔 "ting ting" khi có order mới
}

class _SoundConfig {
  final String file;
  final _HapticType haptic;

  const _SoundConfig(this.file, this.haptic);
}

enum _HapticType { light, medium, heavy, selection, none }

const _soundConfigs = {
  AppSound.loginSuccess: _SoundConfig('login_success.mp3', _HapticType.medium),
  AppSound.loginError: _SoundConfig('error.mp3', _HapticType.heavy),
  AppSound.matchJoined: _SoundConfig('match_join.mp3', _HapticType.medium),
  AppSound.matchLeft: _SoundConfig('match_leave.mp3', _HapticType.light),
  AppSound.matchCreated: _SoundConfig('match_create.mp3', _HapticType.heavy),
  AppSound.matchCompleted:
      _SoundConfig('match_complete.mp3', _HapticType.heavy),
  AppSound.messageSent: _SoundConfig('message_sent.mp3', _HapticType.light),
  AppSound.messageReceived:
      _SoundConfig('message_received.mp3', _HapticType.light),
  AppSound.friendAccepted:
      _SoundConfig('friend_accept.mp3', _HapticType.medium),
  AppSound.friendRequest: _SoundConfig('notification.mp3', _HapticType.light),
  AppSound.postLiked: _SoundConfig('like.mp3', _HapticType.light),
  AppSound.postUnliked: _SoundConfig('unlike.mp3', _HapticType.selection),
  AppSound.notificationPop: _SoundConfig('notification.mp3', _HapticType.light),
  AppSound.achievementUnlocked:
      _SoundConfig('achievement.mp3', _HapticType.heavy),
  AppSound.walletDeposit:
      _SoundConfig('wallet_success.mp3', _HapticType.medium),
  AppSound.walletError: _SoundConfig('error.mp3', _HapticType.heavy),
  AppSound.tabSwitch: _SoundConfig('tab_switch.mp3', _HapticType.selection),
  AppSound.newOrder:
      _SoundConfig('wallet_success.mp3', _HapticType.medium), // ting ting!
};

class AppSoundService {
  AppSoundService._();

  static bool _soundEnabled = true;
  static bool _hapticEnabled = true;
  static bool _initialized = false;
  static final Map<String, Source> _sources = {};

  static const _prefSoundKey = 'app_sound_enabled';

  /// Khởi tạo và nạp sẵn (warm-up) âm thanh để giảm latency
  static Future<void> init() async {
    if (_initialized) return;
    // 🚫 Skip audio init on Web (Chrome Autoplay policy)
    if (kIsWeb) {
      debugPrint('[Sound] Web platform detected — audio disabled.');
      _soundEnabled = false;
      _initialized = true;
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      _soundEnabled = prefs.getBool(_prefSoundKey) ?? true;
      _hapticEnabled = prefs.getBool('notif_vibration') ?? true;

      // 🔥 WARM UP — Nạp sẵn audio sources vào bộ nhớ
      if (_soundEnabled) {
        final warmUpPlayer = AudioPlayer();
        for (var config in _soundConfigs.values) {
          final fileName = config.file.toLowerCase();
          final source = AssetSource('sounds/$fileName');
          _sources[config.file] = source;

          warmUpPlayer.setSource(source).catchError((e) {
            debugPrint('[Sound] Warm-up skipped for $fileName: $e');
          });
        }
        Future.delayed(
            const Duration(seconds: 2), () => warmUpPlayer.dispose());
      }

      _initialized = true;
      debugPrint(
          '[Sound] Initialized (Sound: $_soundEnabled, Haptic: $_hapticEnabled)');
    } catch (e) {
      debugPrint('[Sound] Init error: $e');
    }
  }

  /// Phát âm thanh với volume tùy chỉnh và fallback haptic
  /// [volume] từ 0.0 đến 1.0 (mặc định 1.0)
  static Future<void> play(AppSound sound, {double volume = 1.0}) async {
    // 🚫 No-op on Web
    if (kIsWeb) return;

    final config = _soundConfigs[sound];
    if (config == null) return;

    bool played = false;
    if (_soundEnabled) {
      played = await _playAudio(config.file, volume: volume);
    }

    // Fallback haptic nếu không phát được âm thanh hoặc âm thanh bị tắt
    if (_hapticEnabled && (!played || !_soundEnabled)) {
      await _haptic(config.haptic);
    }
  }

  static Future<bool> _playAudio(String fileName, {double volume = 1.0}) async {
    AudioPlayer? player;
    try {
      player = AudioPlayer();
      await player.setVolume(volume);

      final source =
          _sources[fileName] ?? AssetSource('sounds/${fileName.toLowerCase()}');

      await player.setSource(source);
      await player.play(source);

      // ✅ Memory Management: Dispose sau khi phát xong
      player.onPlayerComplete.listen((event) {
        player!.dispose();
        player = null;
      });

      return true;
    } catch (e) {
      debugPrint('[Sound] Safe play failed for $fileName: $e');
      player?.dispose();
      return false;
    }
  }

  static Future<void> _haptic(_HapticType type) async {
    try {
      switch (type) {
        case _HapticType.light:
          await HapticFeedback.lightImpact();
          break;
        case _HapticType.medium:
          await HapticFeedback.mediumImpact();
          break;
        case _HapticType.heavy:
          await HapticFeedback.heavyImpact();
          break;
        case _HapticType.selection:
          await HapticFeedback.selectionClick();
          break;
        case _HapticType.none:
          break;
      }
    } catch (e) {
      // Safe haptic fallback
      debugPrint('[Sound] Haptic error: $e');
    }
  }

  // --- Settings Control ---

  static Future<void> setSoundEnabled(bool value) async {
    _soundEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefSoundKey, value);
  }

  static Future<void> setHapticEnabled(bool value) async {
    _hapticEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notif_vibration', value);
  }

  static bool get isSoundEnabled => _soundEnabled;
  static bool get isHapticEnabled => _hapticEnabled;
}
