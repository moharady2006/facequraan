import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';

class QuranBackgroundAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player = AudioPlayer();

  void Function()? onSkipNextCallback;
  void Function()? onSkipPreviousCallback;
  void Function()? onStopCallback;
  void Function(void Function() onComplete)? onTrackCompleted;

  QuranBackgroundAudioHandler() {
    _configure();
    _player.onPlayerComplete.listen((_) {
      onTrackCompleted?.call(() {});
    });
  }

  Future<void> _configure() async {
    await _player.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: true,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gain,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: {AVAudioSessionOptions.mixWithOthers},
        ),
      ),
    );
    await _player.setReleaseMode(ReleaseMode.stop);
  }

  Future<void> playAyahUrl({
    required String url,
    required String title,
    required String artist,
  }) async {
    mediaItem.add(
      MediaItem(
        id: url,
        title: title,
        artist: artist,
        album: 'facequran',
      ),
    );

    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          MediaControl.pause,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seekTo,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: AudioProcessingState.loading,
        playing: true,
      ),
    );

    await _configure();
    await _player.stop();
    await _player.play(UrlSource(url));

    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.ready,
        playing: true,
      ),
    );
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    playbackState.add(playbackState.value.copyWith(playing: false));
  }

  @override
  Future<void> play() async {
    await _player.resume();
    playbackState.add(playbackState.value.copyWith(playing: true));
  }

  @override
  Future<void> skipToNext() async {
    onSkipNextCallback?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    onSkipPreviousCallback?.call();
  }

  @override
  Future<void> stop() async {
    onStopCallback?.call();
    await _player.stop();
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    await super.stop();
  }

  Future<void> disposeHandler() async {
    await _player.dispose();
  }
}
