import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// AppAudioService - Centralized, Singleton Audio Player Service for the entire app.
///
/// Complies with `just_audio_background`, which strictly supports only a single
/// active `AudioPlayer` instance across the entire application lifecycle.
///
/// Screens must NEVER instantiate `AudioPlayer()` directly and must NEVER call
/// `player.dispose()`. Instead, screens use [AppAudioService.instance] or
/// `ref.watch(appAudioServiceProvider)` and call `pause()` or `stop()`.
class AppAudioService {
  AppAudioService._() {
    _initErrorHandling();
  }

  static final AppAudioService instance = AppAudioService._();

  /// The single, global AudioPlayer instance.
  final AudioPlayer _player = AudioPlayer();

  AudioPlayer get player => _player;

  /// Identifier for the current playback context (e.g. 'quran_page', 'surah_preview', 'story')
  String? _activeContext;
  String? get activeContext => _activeContext;

  void _initErrorHandling() {
    _player.setVolume(1.0);
    _player.playbackEventStream.listen(
      (event) {},
      onError: (Object e, StackTrace st) {
        debugPrint('[AppAudioService] Playback error: $e');
      },
    );
  }

  /// Sets an [AudioSource] and starts playback.
  /// Automatically stops any existing playback before setting a new source.
  Future<void> playSource(
    AudioSource source, {
    String? contextId,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    _activeContext = contextId;
    try {
      if (_player.playing) {
        await _player.stop();
      }
      await _player.setVolume(1.0);
      await _player.setAudioSource(
        source,
        initialIndex: initialIndex,
        initialPosition: initialPosition,
      );
      await _player.play();
    } catch (e) {
      debugPrint('[AppAudioService] Error setting audio source: $e');
      rethrow;
    }
  }

  /// Plays a remote or local audio URL directly.
  Future<void> playUrl(
    String url, {
    String? contextId,
    MediaItem? tag,
    Duration? initialPosition,
  }) async {
    final mediaTag = tag ??
        MediaItem(
          id: url,
          title: 'تلاوة صوتية',
          artist: 'ميقات',
        );
    final source = AudioSource.uri(
      Uri.parse(url),
      tag: mediaTag,
    );
    await playSource(
      source,
      contextId: contextId,
      initialPosition: initialPosition,
    );
  }

  /// Resumes playback.
  Future<void> play() async {
    await _player.setVolume(1.0);
    await _player.play();
  }

  /// Pauses playback.
  Future<void> pause() => _player.pause();

  /// Stops playback without disposing the singleton player.
  Future<void> stop() async {
    _activeContext = null;
    await _player.stop();
  }

  /// Seeks to a position or index.
  Future<void> seek(Duration position, {int? index}) =>
      _player.seek(position, index: index);

  /// Streams for UI reactivity
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  Stream<SequenceState?> get sequenceStateStream => _player.sequenceStateStream;

  PlayerState get playerState => _player.playerState;
  bool get isPlaying => _player.playing;
  AudioSource? get audioSource => _player.audioSource;
}

/// Riverpod provider for AppAudioService
final appAudioServiceProvider = Provider<AppAudioService>((ref) {
  return AppAudioService.instance;
});

/// Riverpod provider for the underlying single AudioPlayer
final globalAudioPlayerProvider = Provider<AudioPlayer>((ref) {
  return AppAudioService.instance.player;
});
