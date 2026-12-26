import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProphetStory {
  final String id;
  final String title;
  final String prophetName;
  final String summary;
  final String fullText;
  final String audioUrl;
  final String durationLabel;

  const ProphetStory({
    required this.id,
    required this.title,
    required this.prophetName,
    required this.summary,
    required this.fullText,
    required this.audioUrl,
    required this.durationLabel,
  });
}

const List<ProphetStory> prophetStories = [
  ProphetStory(
    id: 'adam',
    title: 'قصة آدم عليه السلام',
    prophetName: 'آدم عليه السلام',
    summary: 'بداية الخلق، السجود، الهبوط إلى الأرض، والتوبة.',
    fullText:
        'خلق الله آدم عليه السلام بيده وأسجد له الملائكة تكريماً، ثم أسكنه وزوجه الجنة، فلما وسوس لهما الشيطان تابا إلى الله فتاب عليهما وجعلهما في الأرض لعمارتها.',
    audioUrl: 'https://example.com/prophets/adam.mp3',
    durationLabel: '١٢ دقيقة',
  ),
];

class ProphetsAudioController {
  final AudioPlayer player = AudioPlayer();

  Future<void> playStory(ProphetStory story) async {
    await player.stop();
    await player.play(UrlSource(story.audioUrl));
  }

  Future<void> pause() => player.pause();
  Future<void> resume() => player.resume();
  Future<void> stop() => player.stop();
  Future<void> seekTo(Duration position) => player.seek(position);
  Future<void> dispose() => player.dispose();
}

class ProphetsStoriesPage extends StatefulWidget {
  final Future<void> Function()? onBeforePlayStory;

  const ProphetsStoriesPage({super.key, this.onBeforePlayStory});

  @override
  State<ProphetsStoriesPage> createState() => _ProphetsStoriesPageState();
}

class _ProphetsStoriesPageState extends State<ProphetsStoriesPage> {
  static const String _kListenedKey = 'prophets_listened_ids_v1';
  static const Color fbBlue = Color(0xFF1877F2);
  static const Color readGreen = Color(0xFF2E7D32);

  final ProphetsAudioController _audio = ProphetsAudioController();
  final Set<String> _listenedIds = {};

  String? _activeStoryId;
  bool _isPlaying = false;
  bool _isLoading = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  @override
  void initState() {
    super.initState();
    _loadListened();
    _stateSub = _audio.player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _isPlaying = state == PlayerState.playing;
        if (state == PlayerState.completed) {
          _isPlaying = false;
          _position = Duration.zero;
        }
      });
    });
    _posSub = _audio.player.onPositionChanged.listen((pos) {
      if (!mounted) return;
      setState(() => _position = pos);
    });
    _durSub = _audio.player.onDurationChanged.listen((dur) {
      if (!mounted) return;
      setState(() => _duration = dur);
    });
  }

  Future<void> _loadListened() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_kListenedKey) ?? const [];
    if (!mounted) return;
    setState(() {
      _listenedIds
        ..clear()
        ..addAll(saved);
    });
  }

  Future<void> _markListened(String id) async {
    if (_listenedIds.contains(id)) return;
    setState(() => _listenedIds.add(id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kListenedKey, _listenedIds.toList());
  }

  Future<void> _togglePlay(ProphetStory story) async {
    if (_activeStoryId == story.id && _isPlaying) {
      await _audio.pause();
      return;
    }
    if (_activeStoryId == story.id &&
        !_isPlaying &&
        _position > Duration.zero) {
      await _audio.resume();
      return;
    }
    if (widget.onBeforePlayStory != null) {
      await widget.onBeforePlayStory!();
    }
    setState(() {
      _activeStoryId = story.id;
      _isLoading = true;
      _position = Duration.zero;
      _duration = Duration.zero;
    });
    try {
      await _audio.playStory(story);
      await _markListened(story.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر تشغيل القصة الصوتية، تحقق من الرابط والاتصال.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _audio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeStory = _activeStoryId == null
        ? null
        : prophetStories.firstWhere(
            (s) => s.id == _activeStoryId,
            orElse: () => prophetStories.first,
          );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF0F2F5),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF050505),
          elevation: 0.5,
          title: const Text(
            'قصص الأنبياء الصوتية',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: prophetStories.length,
                itemBuilder: (context, index) {
                  final story = prophetStories[index];
                  final isCurrent = _activeStoryId == story.id;
                  final isListened = _listenedIds.contains(story.id);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  story.title,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (isListened)
                                const Icon(
                                  Icons.check_circle,
                                  color: readGreen,
                                  size: 20,
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(story.fullText),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            onPressed: () => _togglePlay(story),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isCurrent ? readGreen : fbBlue,
                              foregroundColor: Colors.white,
                            ),
                            icon: _isLoading && isCurrent
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    isCurrent && _isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                            label: Text(
                              isCurrent && _isPlaying ? 'إيقاف مؤقت' : 'استماع',
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            if (activeStory != null)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(activeStory.title)),
                        IconButton(
                          onPressed: () async {
                            await _audio.stop();
                            if (!mounted) return;
                            setState(() {
                              _activeStoryId = null;
                              _isPlaying = false;
                              _position = Duration.zero;
                            });
                          },
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    Slider(
                      value: _duration.inSeconds > 0
                          ? _position.inSeconds
                              .clamp(0, _duration.inSeconds)
                              .toDouble()
                          : 0,
                      max: _duration.inSeconds > 0
                          ? _duration.inSeconds.toDouble()
                          : 1,
                      onChanged: (val) =>
                          _audio.seekTo(Duration(seconds: val.round())),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_formatDuration(_position)),
                        Text(_formatDuration(_duration)),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
