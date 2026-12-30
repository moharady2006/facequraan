import 'dart:async';
import 'dart:convert';
import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'adhkar_data.dart';
import 'data/prophet_stories_audio.dart';

final GlobalKey<NavigatorState> faceQuranNavigatorKey =
    GlobalKey<NavigatorState>();

QuranBackgroundAudioHandler? quranAudioHandler;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  try {
    quranAudioHandler = await AudioService.init(
      builder: () => QuranBackgroundAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.facequran.audio.channel',
        androidNotificationChannelName: 'تلاوة القرآن الكريم',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  } catch (_) {
    quranAudioHandler = null;
  }

  runApp(const FaceQuranApp());
}

class QuranBackgroundAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player = AudioPlayer();

  void Function()? onSkipNextCallback;
  void Function()? onSkipPreviousCallback;
  void Function()? onStopCallback;
  void Function()? onTrackCompletedCallback;

  QuranBackgroundAudioHandler() {
    _configure();
    _player.onPlayerComplete.listen((_) {
      onTrackCompletedCallback?.call();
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
        album: 'Facequran',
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
        systemActions: const {MediaAction.seek},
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

  Future<void> playAssetTrack({
    required String assetPath,
    required String title,
    required String artist,
  }) async {
    mediaItem.add(
      MediaItem(
        id: assetPath,
        title: title,
        artist: artist,
        album: 'Facequran',
      ),
    );

    playbackState.add(
      playbackState.value.copyWith(
        controls: const [MediaControl.stop],
        processingState: AudioProcessingState.loading,
        playing: true,
      ),
    );

    await _configure();
    await _player.stop();
    await _player.play(AssetSource(assetPath));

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
  Future<void> skipToNext() async => onSkipNextCallback?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPreviousCallback?.call();

  @override
  Future<void> stop() async {
    playbackState.add(
      playbackState.value.copyWith(
        controls: const [],
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    final cb = onStopCallback;
    onStopCallback = null;
    cb?.call();

    unawaited(_player.stop().catchError((_) {}));
    unawaited(super.stop().catchError((_) {}));
  }

  Future<void> disposeHandler() async => _player.dispose();
}

class MindDhikrAudioReminder {
  MindDhikrAudioReminder({
    required this.player,
    this.onPhraseChanged,
  });

  static const List<(String text, String asset)> tracks = [
    ('اللهم صل على محمد', 'audio/dhikr_1_salawat.mp3'),
    ('سبحان الله وبحمده', 'audio/dhikr_2_subhan_bihamdih.mp3'),
    ('سبحان الله العظيم', 'audio/dhikr_3_subhan_azim.mp3'),
    ('الله أكبر', 'audio/dhikr_4_allahu_akbar.mp3'),
    ('الحمد لله', 'audio/dhikr_5_alhamdulillah.mp3'),
    ('سبحان الله', 'audio/dhikr_6_subhan_allah.mp3'),
    ('لا إله إلا أنت سبحانك', 'audio/dhikr_7_la_ilaha_illa_anta.mp3'),
  ];

  final AudioPlayer player;
  final void Function(String phrase)? onPhraseChanged;

  Timer? _timer;
  bool _enabled = false;
  int _index = 0;

  bool get isEnabled => _enabled;

  Future<void> loadAndSync(Duration interval) async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool('dhikr_10m_audio_enabled') ?? false;
    _index = prefs.getInt('dhikr_10m_audio_index') ?? 0;
    if (_enabled) {
      start(interval: interval, playImmediately: false);
    }
  }

  Future<void> setEnabled(
    bool value, {
    Duration interval = const Duration(minutes: 10),
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dhikr_10m_audio_enabled', value);
    if (value) {
      start(interval: interval, playImmediately: true);
    } else {
      stop();
    }
  }

  void start({
    Duration interval = const Duration(minutes: 10),
    bool playImmediately = false,
  }) {
    stop();
    _enabled = true;
    if (playImmediately) {
      unawaited(playNext());
    }
    _timer = Timer.periodic(interval, (_) => unawaited(playNext()));
  }

  void stop() {
    _enabled = false;
    _timer?.cancel();
    _timer = null;
    unawaited(player.stop().catchError((_) {}));
  }

  Future<void> playNext() async {
    if (!_enabled) return;
    final track = tracks[_index % tracks.length];
    _index = (_index + 1) % tracks.length;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('dhikr_10m_audio_index', _index);

    onPhraseChanged?.call(track.$1);

    try {
      if (quranAudioHandler != null) {
        await quranAudioHandler!.playAssetTrack(
          assetPath: track.$2,
          title: track.$1,
          artist: 'تذكير كل 10 دقائق • Facequran',
        );
      } else {
        await player.setReleaseMode(ReleaseMode.stop);
        await player.stop();
        await player.play(AssetSource(track.$2));
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    stop();
    await player.dispose();
  }
}

class FaceQuranApp extends StatelessWidget {
  const FaceQuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: faceQuranNavigatorKey,
      title: 'Facequran',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF1877F2),
        scaffoldBackgroundColor: const Color(0xFFF0F2F5),
        fontFamily: 'Cairo',
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: SplashWelcomeScreen(),
      ),
    );
  }
}

class SplashWelcomeScreen extends StatefulWidget {
  const SplashWelcomeScreen({super.key});

  @override
  State<SplashWelcomeScreen> createState() => _SplashWelcomeScreenState();
}

class _SplashWelcomeScreenState extends State<SplashWelcomeScreen> {
  static const fbBlue = Color(0xFF1877F2);
  static const String _abdulBasitBasmalaUrl =
      'https://everyayah.com/data/Abdul_Basit_Murattal_192kbps/001001.mp3';

  final AudioPlayer _splashPlayer = AudioPlayer();
  StreamSubscription<void>? _completeSub;
  Completer<void>? _audioFinishedCompleter;
  Timer? _fallbackTimer;
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    unawaited(_playBasmalaAndNavigate());
  }

  void _navigateToFeed() {
    if (!mounted || _isNavigating) return;
    _isNavigating = true;
    _fallbackTimer?.cancel();
    unawaited(_splashPlayer.stop().catchError((_) {}));

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (_, __, ___) => const Directionality(
          textDirection: TextDirection.rtl,
          child: QuranFeedPage(),
        ),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOut,
          ),
          child: child,
        ),
      ),
    );
  }

  Future<void> _playBasmalaAndNavigate() async {
    _audioFinishedCompleter = Completer<void>();

    _completeSub = _splashPlayer.onPlayerComplete.listen((_) {
      if (_audioFinishedCompleter != null &&
          !_audioFinishedCompleter!.isCompleted) {
        _audioFinishedCompleter!.complete();
      }
    });

    _fallbackTimer = Timer(const Duration(seconds: 12), _navigateToFeed);

    try {
      await _splashPlayer.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: {AVAudioSessionOptions.mixWithOthers},
          ),
        ),
      );
      await _splashPlayer.setReleaseMode(ReleaseMode.stop);
      await _splashPlayer
          .play(UrlSource(_abdulBasitBasmalaUrl))
          .timeout(const Duration(seconds: 8));

      await _audioFinishedCompleter!.future;
    } catch (_) {
    } finally {
      _navigateToFeed();
    }
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    unawaited(_completeSub?.cancel() ?? Future.value());
    unawaited(_splashPlayer.stop().catchError((_) {}));
    unawaited(_splashPlayer.dispose().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: fbBlue,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Facequran',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                ),
              ),
              SizedBox(height: 18),
              _ThreeDotsLoader(),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreeDotsLoader extends StatefulWidget {
  const _ThreeDotsLoader();

  @override
  State<_ThreeDotsLoader> createState() => _ThreeDotsLoaderState();
}

class _ThreeDotsLoaderState extends State<_ThreeDotsLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_ctrl.value - i * 0.22) % 1.0;
            final normPhase = phase < 0 ? phase + 1.0 : phase;
            final scale = 0.65 +
                0.45 *
                    (1.0 - (normPhase - 0.5).abs() * 2.0).clamp(0.0, 1.0);
            final opacity = 0.35 +
                0.65 *
                    (1.0 - (normPhase - 0.5).abs() * 2.0).clamp(0.0, 1.0);

            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 5),
              child: Opacity(
                opacity: opacity,
                child: Transform.scale(
                  scale: scale,
                  child: const SizedBox(
                    width: 10,
                    height: 10,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _AppBrandLogoAvatar extends StatelessWidget {
  final double radius;

  const _AppBrandLogoAvatar({this.radius = 19});

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF1877F2),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFE7F3FF), width: 1.5),
        ),
        child: ClipOval(
          child: Image.asset(
            'lib/assets/app_logo.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Icon(
              Icons.menu_book_rounded,
              color: Colors.white,
              size: radius * 1.05,
            ),
          ),
        ),
      ),
    );
  }
}

String _formatSurahTitleOnce(String rawName) {
  final clean = rawName.trim();
  if (clean.isEmpty) return '';
  final normalized = _normalizeArabic(clean);
  if (normalized.startsWith('سوره') || clean.startsWith('سورة')) {
    return clean;
  }
  return 'سورة $clean';
}

String _localizeRevelationType(String raw) {
  final lower = raw.trim().toLowerCase();
  if (lower == 'meccan' || lower.contains('مك')) return 'مكية';
  if (lower == 'medinan' || lower.contains('مدن')) return 'مدنية';
  return raw;
}

class MuezzinVoice {
  final String id;
  final String nameAr;
  final String sampleUrl;

  const MuezzinVoice({
    required this.id,
    required this.nameAr,
    required this.sampleUrl,
  });
}

const List<MuezzinVoice> muezzinVoices = [
  MuezzinVoice(
    id: 'makkah',
    nameAr: 'أذان الحرم المكي',
    sampleUrl: 'https://www.islamcan.com/audio/adhan/azan1.mp3',
  ),
  MuezzinVoice(
    id: 'madinah',
    nameAr: 'أذان المسجد النبوي',
    sampleUrl: 'https://www.islamcan.com/audio/adhan/azan2.mp3',
  ),
  MuezzinVoice(
    id: 'alafasy',
    nameAr: 'مشاري راشد العفاسي',
    sampleUrl: 'https://www.islamcan.com/audio/adhan/azan3.mp3',
  ),
  MuezzinVoice(
    id: 'abdul_basit',
    nameAr: 'عبد الباسط عبد الصمد',
    sampleUrl: 'https://www.islamcan.com/audio/adhan/azan4.mp3',
  ),
  MuezzinVoice(
    id: 'nafees',
    nameAr: 'ناصر القطامي',
    sampleUrl: 'https://www.islamcan.com/audio/adhan/azan5.mp3',
  ),
];

const List<(String key, String label)> prayerKeys = [
  ('Fajr', 'الفجر'),
  ('Sunrise', 'الشروق'),
  ('Dhuhr', 'الظهر'),
  ('Asr', 'العصر'),
  ('Maghrib', 'المغرب'),
  ('Isha', 'العشاء'),
];

class QuranRadioStation {
  final String name;
  final String reciter;
  final List<String> streamUrls;
  final String? officialPageUrl;

  const QuranRadioStation({
    required this.name,
    required this.reciter,
    required this.streamUrls,
    this.officialPageUrl,
  });

  String get streamUrl => streamUrls.isNotEmpty ? streamUrls.first : '';
}

const List<QuranRadioStation> fallbackQuranRadioStations = [
  QuranRadioStation(
    name: 'إذاعة القرآن الكريم - القاهرة',
    reciter: 'بث مباشر • القاهرة (98.2 FM)',
    streamUrls: [
      'https://stream.radiojar.com/8s5u5tpdtwzuv',
      'https://backup.qurango.net/radio/cairo_quran',
      'https://n01.radiojar.com/8s5u5tpdtwzuv',
    ],
    officialPageUrl: 'https://misrquran.gov.eg/',
  ),
  QuranRadioStation(
    name: 'إذاعة مشاري العفاسي',
    reciter: 'بث مباشر • QuranGo',
    streamUrls: ['https://backup.qurango.net/radio/mishary_alafasi'],
  ),
  QuranRadioStation(
    name: 'إذاعة عبد الباسط عبد الصمد',
    reciter: 'بث مباشر • QuranGo',
    streamUrls: [
      'https://backup.qurango.net/radio/abdulbasit_abdulsamad_mojawwad',
    ],
  ),
  QuranRadioStation(
    name: 'إذاعة محمد صديق المنشاوي',
    reciter: 'بث مباشر • QuranGo',
    streamUrls: [
      'https://backup.qurango.net/radio/mohammed_siddiq_alminshawi',
    ],
  ),
  QuranRadioStation(
    name: 'إذاعة محمود خليل الحصري',
    reciter: 'بث مباشر • QuranGo',
    streamUrls: [
      'https://backup.qurango.net/radio/mahmoud_khalil_alhussary',
    ],
  ),
];

bool _isValidStreamUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.host.isEmpty) return false;
  return uri.scheme == 'https' || uri.scheme == 'http';
}

const String _muawwidhatText =
    '﴿قُلْ هُوَ اللَّهُ أَحَدٌ (1) اللَّهُ الصَّمَدُ (2) لَمْ يَلِدْ وَلَمْ يُولَدْ (3) وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ (4)﴾ [سورة الإخلاص]\n'
    '(ثلاث مرّات). رواه الترمذي.\n\n'
    '﴿قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ (1) مِن شَرِّ مَا خَلَقَ (2) وَمِن شَرِّ غَاسِقٍ إِذَا وَقَبَ (3) وَمِن شَرِّ النَّفَّاثَاتِ فِي الْعُقَدِ (4) وَمِن شَرِّ حَاسِدٍ إِذَا حَسَدَ (5)﴾ [سورة الفلق]\n'
    '(ثلاث مرّات). رواه الترمذي.\n\n'
    '﴿قُلْ أَعُوذُ بِرَبِّ النَّاسِ (1) مَلِكِ النَّاسِ (2) إِلَٰهِ النَّاسِ (3) مِن شَرِّ الْوَسْوَاسِ الْخَنَّاسِ (4) الَّذِي يُوَسْوِسُ فِي صُدُورِ النَّاسِ (5) مِنَ الْجِنَّةِ وَالنَّاسِ (6)﴾ [سورة الناس]\n'
    '(ثلاث مرّات). رواه الترمذي.';

const List<DhikrItem> customMorningAdhkar = [
  DhikrItem(
    title: 'قراءة آية الكرسي',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        '﴿ اللَّهُ لَا إِلَهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ لَهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الْأَرْضِ مَنْ ذَا الَّذِي يَشْفَعُ عِنْدَهُ إِلَّا بِإِذْنِهِ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ وَلَا يُحِيطُونَ بِشَيْءٍ مِنْ عِلْمِهِ إِلَّا بِمَا شَاءَ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالْأَرْضَ وَلاَ يَؤُودُهُ حِفْظُهُمَا وَهُوَ الْعَلِيُّ الْعَظِيمُ ﴾\n[البقرة: 255]، رواه الحاكم وابن حبان.',
  ),
  DhikrItem(
    title: 'فطرة الإسلام',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'أصبحنا على فطرة الإسلام وكلِمة الإخلاص، ودين نبينا محمد صلى الله عليه وسلم، ومِلَّةِ أبينا إبراهيم، حنيفاً مسلماً، وما كان من المشركين. رواه أحمد.',
  ),
  DhikrItem(
    title: 'رضيت بالله ربا',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'رضيت بالله ربا، وبالإسلام دينا، وبمحمد صلى الله عليه وسلم نبياً. رواه أصحاب السنن.',
  ),
  DhikrItem(
    title: 'سؤال العلم والرزق والعمل',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم إني أسألك علماً نافعاً، ورزقاً طيباً، وعملاً متقبلاً. رواه ابن ماجه.',
  ),
  DhikrItem(
    title: 'بك أصبحنا وبك أمسينا',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم بك أصبحنا، وبك أمسينا، وبك نحيا، وبك نموت، وإليك النشور. رواه أصحاب السنن عدا النسائي.',
  ),
  DhikrItem(
    title: 'التوحيد المطلق',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير. رواه البزار والطبراني في "الدعاء".',
  ),
  DhikrItem(
    title: 'الاستغاثة بالحي القيوم',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'يا حيُّ يا قيوم برحمتك أستغيثُ، أصلح لي شأني كله، ولا تَكلني إلى نفسي طَرْفَةَ عين أبدًا. رواه البزار.',
  ),
  DhikrItem(
    title: 'سيد الاستغفار',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم أنت ربي، لا إله إلا أنت، خلقتني وأنا عبدُك، وأنا على عهدِك ووعدِك ما استطعتُ، أعوذ بك من شر ما صنعتُ، أبوءُ لَكَ بنعمتكَ عَلَيَّ، وأبوء بذنبي، فاغفر لي، فإنه لا يغفرُ الذنوب إلا أنت. رواه البخاري.',
  ),
  DhikrItem(
    title: 'فاطر السموات والأرض',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم فاطر السموات والأرض، عالم الغيب والشهادة، رب كل شيء ومليكه، أشهد أن لا إله إلا أنت، أعوذ بك من شرّ نفسي، ومن شرّ الشيطان وشركه، وأن أقترف على نفسي سوءا، أو أجره إلى مسلم. رواه الترمذي.',
  ),
  DhikrItem(
    title: 'أصبحنا وأصبح الملك لله',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'أصبحنا وأصبح الملك لله، والحمد لله ولا إله إلا الله وحده لا شريك له، له الملك وله الحمد، وهو على كل شيء قدير، أسألك خير ما في هذا اليوم، وخير ما بعده، وأعوذ بك من شر هذا اليوم، وشر ما بعده، وأعوذ بك من الكسل وسوء الكبر، وأعوذ بك من عذاب النار وعذاب القبر. رواه مسلم.',
  ),
  DhikrItem(
    title: 'العفو والعافية والحفظ',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم إني أسألك العفو والعافية في الدنيا والآخرة، اللهم أسألك العفو والعافية في ديني ودنياي وأهلي ومالي، اللهم استر عوراتي، وآمن روعاتي، واحفظني من بين يدي، ومن خلفي، وعن يميني، وعن شمالي، ومن فوقي، وأعوذ بك أن أغتال من تحتي. رواه أبو داود وابن ماجه.',
  ),
  DhikrItem(
    title: 'بسم الله الذي لا يضر',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text:
        'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء، وهو السميع العليم. (ثلاث مرات). رواه أصحاب السنن عدا النسائي.',
  ),
  DhikrItem(
    title: 'سبحان الله عدد خلقه',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text:
        'سبحان الله عدد خلقه، سبحان الله رضا نفسه، سبحان الله زنة عرشه، سبحان الله مداد كلماته. (ثلاث مرات). رواه مسلم.',
  ),
  DhikrItem(
    title: 'اللهم عافني في بدني',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text:
        'اللهم عافني في بدني، اللهم عافني في سمعي، اللهم عافني في بصري، لا إله إلا أنت، اللهم إني أعوذ بك من الكفر والفقر، اللهم إني أعوذ بك من عذاب القبر، لا إله إلا أنت. (ثلاث مرات). رواه أبو داود.',
  ),
  DhikrItem(
    title: 'المعوذات',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text: _muawwidhatText,
  ),
  DhikrItem(
    title: 'حسبي الله',
    countLabel: 'سبع مرات',
    targetCount: 7,
    text:
        '{حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم} (التوبة:129). (سبع مرات). رواه أبو داود.',
  ),
  DhikrItem(
    title: 'اللهم إني أصبحت أُشهدك',
    countLabel: 'أربع مرات',
    targetCount: 4,
    text:
        'اللهم إني أصبحت، أُشهدك وأُشهد حملة عرشك وملائكتك وجميع خلقك أنك أنت الله، وحدك لا شريك لك وأن محمداً عبدك ورسولك. (أربع مرات). أبو داود والترمذي.',
  ),
  DhikrItem(
    title: 'يحيي ويميت',
    countLabel: 'عشر مرات',
    targetCount: 10,
    text:
        'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، يحيي ويميت، وهو على كل شيء قدير. (عشر مرات). رواه ابن حبان.',
  ),
  DhikrItem(
    title: 'سبحان الله وبحمده',
    countLabel: 'مائة مرة أو أكثر',
    targetCount: 100,
    text:
        'سبحان الله وبحمده. أو: سبحان الله العظيم وبحمده. (مائة مرة أو أكثر). رواه مسلم.',
  ),
  DhikrItem(
    title: 'أستغفر الله',
    countLabel: 'مائة مرة',
    targetCount: 100,
    text: 'أستغفر الله. (مائة مرة). رواه ابن أبي شيبة.',
  ),
  DhikrItem(
    title: 'التسبيح والتحميد والتكبير والتهليل',
    countLabel: 'مائة مرة أو أكثر',
    targetCount: 100,
    text:
        'سبحان الله، والحمد لله، والله أكبر، لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير. (مائة مرّةٍ أو أكثر). رواه الترمذي.',
  ),
];

const List<DhikrItem> customEveningAdhkar = [
  DhikrItem(
    title: 'قراءة آية الكرسي',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        '{الله لا إله إلا هو الحي القيوم لا تأخذه سنة ولا نوم له ما في السماوات وما في الأرض من ذا الذي يشفع عنده إلا بإذنه يعلم ما بين أيديهم وما خلفهم ولا يحيطون بشيء من علمه إلا بما شاء وسع كرسيه السماوات والأرض ولا يؤده حفظهما وهو العلي العظيم} (البقرة:255). رواه الحاكم وابن حبان.',
  ),
  DhikrItem(
    title: 'فطرة الإسلام',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'أمسينا على فطرة الإسلام وكلِمة الإخلاص، ودين نبينا محمد صلى الله عليه وسلم، ومِلَّةِ أبينا إبراهيم، حنيفاً مسلماً، وما كان من المشركين. رواه أحمد.',
  ),
  DhikrItem(
    title: 'رضيت بالله ربا',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'رضيت بالله ربا، وبالإسلام دينا، وبمحمد صلى الله عليه وسلم نبياً. رواه أصحاب السنن.',
  ),
  DhikrItem(
    title: 'بك أمسينا وبك أصبحنا',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم بك أمسينا، وبك أصبحنا، وبك نحيا، وبك نموت، وإليك المصير. رواه أصحاب السنن عدا النسائي.',
  ),
  DhikrItem(
    title: 'التوحيد المطلق',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير. رواه البزار والطبراني في "الدعاء".',
  ),
  DhikrItem(
    title: 'الاستغاثة بالحي القيوم',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'يا حيُّ يا قيوم برحمتك أستغيثُ، أصلح لي شأني كله، ولا تَكلني إلى نفسي طَرْفَةَ عين أبدًا. رواه البزار.',
  ),
  DhikrItem(
    title: 'سيد الاستغفار',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم أنت ربي، لا إله إلا أنت، خلقتني وأنا عبدُك، وأنا على عهدِك ووعدِك ما استطعتُ، أعوذ بك من شر ما صنعتُ، أبوءُ لَكَ بنعمتكَ عَلَيَّ، وأبوء بذنبي، فاغفر لي، فإنه لا يغفرُ الذنوب إلا أنت. رواه البخاري.',
  ),
  DhikrItem(
    title: 'فاطر السموات والأرض',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم فاطر السموات والأرض، عالم الغيب والشهادة، رب كل شيء ومليكه، أشهد أن لا إله إلا أنت، أعوذ بك من شرّ نفسي، ومن شرّ الشيطان وشركه، وأن أقترف على نفسي سوءا، أو أجرُّه إلى مسلم. رواه الترمذي.',
  ),
  DhikrItem(
    title: 'أمسينا وأمسى الملك لله',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'أمسينا وأمسى الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له، اللهم إني أسألك من خير ما في هذه الليلة، وخير ما بعدها، اللهم إني أعوذ بك من شر هذه الليلة وشر ما بعدها، اللهم إني أعوذ بك من الكسل وسوء الكبر، وأعوذ بك من عذاب في النار وعذاب في القبر. رواه مسلم.',
  ),
  DhikrItem(
    title: 'العفو والعافية والحفظ',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم إني أسألك العفو والعافية في الدنيا والآخرة، اللهم أسألك العفو والعافية في ديني ودنياي وأهلي ومالي، اللهم استر عوراتي، وآمن روعاتي، واحفظني من بين يدي، ومن خلفي، وعن يميني، وعن شمالي، ومن فوقي، وأعوذ بك أن أغتال من تحتي. رواه أبو داود وابن ماجه.',
  ),
  DhikrItem(
    title: 'بسم الله الذي لا يضر',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text:
        'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء، وهو السميع العليم. (ثلاث مرات). رواه أصحاب السنن عدا النسائي.',
  ),
  DhikrItem(
    title: 'أعوذ بكلمات الله التامات',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text:
        'أعوذ بكلمات الله التامَّات من شر ما خلق. (ثلاث مرات). رواه مسلم.',
  ),
  DhikrItem(
    title: 'اللهم عافني في بدني',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text:
        'اللهم عافني في بدني، اللهم عافني في سمعي، اللهم عافني في بصري، لا إله إلا أنت، اللهم إني أعوذ بك من الكفر والفقر، اللهم إني أعوذ بك من عذاب القبر، لا إله إلا أنت. (ثلاث مرات). رواه أبو داود.',
  ),
  DhikrItem(
    title: 'المعوذات',
    countLabel: 'ثلاث مرات',
    targetCount: 3,
    text: _muawwidhatText,
  ),
  DhikrItem(
    title: 'حسبي الله',
    countLabel: 'سبع مرات',
    targetCount: 7,
    text:
        'قوله تعالى: {حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم} (التوبة:129). (سبع مرات). رواه أبو داود.',
  ),
  DhikrItem(
    title: 'اللهم إني أمسيت أُشهدك',
    countLabel: 'أربع مرات',
    targetCount: 4,
    text:
        'اللهم إني أمسيت، أُشهدك وأُشهد حملة عرشك وملائكتك وجميع خلقك، أنك أنت الله، وحدك لا شريك لك، وأن محمداً عبدك ورسولك. (أربع مرات). رواه أبو داود والترمذي.',
  ),
  DhikrItem(
    title: 'يحيي ويميت',
    countLabel: 'عشر مرات',
    targetCount: 10,
    text:
        'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، يحيي ويميت، وهو على كل شيء قدير. (عشر مرات). رواه ابن حبان.',
  ),
  DhikrItem(
    title: 'سبحان الله وبحمده',
    countLabel: 'مائة مرة أو أكثر',
    targetCount: 100,
    text:
        'سبحان الله وبحمده. أو: سبحان الله العظيم وبحمده. (مائة مرة أو أكثر). رواه مسلم.',
  ),
  DhikrItem(
    title: 'أستغفر الله',
    countLabel: 'مائة مرة',
    targetCount: 100,
    text: 'أستغفر الله. (مائة مرة). رواه ابن أبي شيبة.',
  ),
  DhikrItem(
    title: 'التسبيح والتحميد والتكبير والتهليل',
    countLabel: 'مائة مرة أو أكثر',
    targetCount: 100,
    text:
        'سبحان الله، والحمد لله، والله أكبر، لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير. (مائة مرة أو أكثر). رواه الترمذي.',
  ),
];

enum AdhkarArtKind {
  morningSun,
  eveningMoon,
  prayerMihrab,
  mountTrack,
  exitDoor,
  enterHome,
}

class AdhkarIllustrationBadge extends StatelessWidget {
  final AdhkarArtKind kind;
  final Color accentColor;
  final double size;

  const AdhkarIllustrationBadge({
    super.key,
    required this.kind,
    required this.accentColor,
    this.size = 54,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Icon(
        _iconForKind(kind),
        color: accentColor,
        size: size * 0.52,
      ),
    );
  }

  static IconData _iconForKind(AdhkarArtKind kind) {
    switch (kind) {
      case AdhkarArtKind.morningSun:
        return Icons.wb_sunny_rounded;
      case AdhkarArtKind.eveningMoon:
        return Icons.nights_stay_rounded;
      case AdhkarArtKind.prayerMihrab:
        return Icons.mosque_rounded;
      case AdhkarArtKind.mountTrack:
        return Icons.directions_car_rounded;
      case AdhkarArtKind.exitDoor:
        return Icons.logout_rounded;
      case AdhkarArtKind.enterHome:
        return Icons.home_rounded;
    }
  }
}

class AdhkarGroupSpec {
  final String prefix;
  final String title;
  final String subtitle;
  final List<DhikrItem> items;
  final Color accentColor;
  final AdhkarArtKind artKind;

  const AdhkarGroupSpec({
    required this.prefix,
    required this.title,
    required this.subtitle,
    required this.items,
    required this.accentColor,
    required this.artKind,
  });
}

String toEnglishNumbers(String input) {
  const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  const english = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  var str = input;
  for (int i = 0; i < arabic.length; i++) {
    str = str.replaceAll(arabic[i], english[i]);
  }
  return str;
}

String toArabicIndicNumbers(int n) {
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return n.toString().split('').map((c) {
    final idx = int.tryParse(c);
    return idx != null ? digits[idx] : c;
  }).join();
}

String _normalizeArabic(String input) {
  var s = toEnglishNumbers(input);
  s = s.replaceAll(
    RegExp(
      r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E8\u06EA-\u06ED]',
    ),
    '',
  );
  return s
      .replaceAll('سورة', '')
      .replaceAll('ٱ', 'ا')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class QuranReciter {
  final String id;
  final String nameAr;
  final String everyAyahFolder;
  final List<String> fallbackFolders;

  const QuranReciter({
    required this.id,
    required this.nameAr,
    required this.everyAyahFolder,
    this.fallbackFolders = const [],
  });

  List<String> get candidateFolders => [everyAyahFolder, ...fallbackFolders];
}

const List<QuranReciter> quranReciters = [
  QuranReciter(
    id: 'alafasy',
    nameAr: 'مشاري راشد العفاسي',
    everyAyahFolder: 'Alafasy_128kbps',
  ),
  QuranReciter(
    id: 'abdul_basit_murattal',
    nameAr: 'عبد الباسط عبد الصمد (مرتل)',
    everyAyahFolder: 'Abdul_Basit_Murattal_192kbps',
  ),
  QuranReciter(
    id: 'abdul_basit_mujawwad',
    nameAr: 'عبد الباسط عبد الصمد (مجود)',
    everyAyahFolder: 'Abdul_Basit_Mujawwad_128kbps',
  ),
  QuranReciter(
    id: 'banna',
    nameAr: 'محمود علي البنا',
    everyAyahFolder: 'Mahmoud_Ali_Al_Banna_32kbps',
  ),
  QuranReciter(
    id: 'mustafa_ismail',
    nameAr: 'مصطفى إسماعيل',
    everyAyahFolder: 'Mustafa_Ismail_48kbps',
  ),
  QuranReciter(
    id: 'fares_abbad',
    nameAr: 'فارس عباد',
    everyAyahFolder: 'Fares_Abbad_64kbps',
  ),
  QuranReciter(
    id: 'ahmed_ajamy',
    nameAr: 'أحمد العجمي',
    everyAyahFolder: 'ahmed_ibn_ali_al_ajamy_128kbps',
    fallbackFolders: [
      'Ahmed_ibn_Ali_al-Ajamy_128kbps',
      'Ahmed_ibn_Ali_al-Ajamy_64kbps_QuranExplorer.Com',
    ],
  ),
  QuranReciter(
    id: 'minshawi_murattal',
    nameAr: 'محمد صديق المنشاوي (مرتل)',
    everyAyahFolder: 'Minshawy_Murattal_128kbps',
  ),
  QuranReciter(
    id: 'minshawi_mujawwad',
    nameAr: 'محمد صديق المنشاوي (مجود)',
    everyAyahFolder: 'Minshawy_Mujawwad_192kbps',
  ),
  QuranReciter(
    id: 'husary',
    nameAr: 'محمود خليل الحصري',
    everyAyahFolder: 'Husary_128kbps',
  ),
  QuranReciter(
    id: 'sudais',
    nameAr: 'عبد الرحمن السديس',
    everyAyahFolder: 'Abdurrahmaan_As-Sudais_192kbps',
  ),
];

class QuranAudioController {
  final AudioPlayer player = AudioPlayer();

  String _pad3(int n) => n.toString().padLeft(3, '0');

  String ayahUrl({
    required QuranReciter reciter,
    required int surahNumber,
    required int ayahNumber,
    String? folderOverride,
  }) {
    final code = '${_pad3(surahNumber)}${_pad3(ayahNumber)}';
    final folder = folderOverride ?? reciter.everyAyahFolder;
    return 'https://everyayah.com/data/$folder/$code.mp3';
  }

  Future<void> _configureBackground() async {
    await player.setAudioContext(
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
    await player.setReleaseMode(ReleaseMode.stop);
  }

  Future<void> playMedia({
    required String url,
    required String title,
    required String artist,
  }) async {
    if (quranAudioHandler != null) {
      await quranAudioHandler!.playAyahUrl(
        url: url,
        title: title,
        artist: artist,
      );
      return;
    }
    await _configureBackground();
    await player.stop();
    await player.play(UrlSource(url));
  }

  Future<void> stopFast() async {
    if (quranAudioHandler != null) {
      unawaited(quranAudioHandler!.stop());
      unawaited(player.stop().catchError((_) {}));
      return;
    }
    unawaited(player.stop().catchError((_) {}));
  }

  Future<void> stop() => stopFast();

  Future<void> dispose() async => player.dispose();
}

class QuranAyahItem {
  final int surahNumber;
  final String surahName;
  final int numberInSurah;
  final String text;

  const QuranAyahItem({
    required this.surahNumber,
    required this.surahName,
    required this.numberInSurah,
    required this.text,
  });
}

class QuranPost {
  final String id;
  final int surahNumber;
  final String surahName;
  final List<String> surahsOnPage;
  final String revelationType;
  final int juzNumber;
  final int pageNumber;
  final int fromAyah;
  final int toAyah;
  final List<QuranAyahItem> ayahs;

  const QuranPost({
    required this.id,
    required this.surahNumber,
    required this.surahName,
    required this.surahsOnPage,
    required this.revelationType,
    required this.juzNumber,
    required this.pageNumber,
    required this.fromAyah,
    required this.toAyah,
    required this.ayahs,
  });
}

class _ParsedQuranPayload {
  final List<QuranPost> posts;
  final List<MapEntry<int, String>> surahIndex;

  const _ParsedQuranPayload({
    required this.posts,
    required this.surahIndex,
  });
}

_ParsedQuranPayload _parseQuranJsonInBackground(String rawJson) {
  final decoded = json.decode(rawJson) as Map<String, dynamic>;
  final rawSurahs = (decoded['data']?['surahs'] ?? decoded['surahs']) as List;

  final Map<int, String> indexMap = {};
  final Map<int, List<QuranAyahItem>> ayahsByPage = {};
  final Map<int, int> juzByPage = {};
  final Map<int, String> revTypeByPage = {};
  final Map<int, List<String>> surahsOnPageMap = {};

  for (final surah in rawSurahs) {
    final sMap = surah as Map<String, dynamic>;
    final int sNum = int.tryParse(sMap['number'].toString()) ?? 1;
    final String sName = sMap['name']?.toString() ?? '';
    indexMap[sNum] = sName;
    final String revType = sMap['revelationType']?.toString() ?? 'مكية';
    final List ayahs = sMap['ayahs'] as List;

    for (final a in ayahs) {
      final aMap = a as Map<String, dynamic>;
      final int page = int.tryParse(aMap['page'].toString()) ?? 1;
      final int juz = int.tryParse(aMap['juz'].toString()) ?? 1;
      final int numInSurah = int.tryParse(aMap['numberInSurah'].toString()) ?? 1;
      final String text = aMap['text']?.toString() ?? '';

      ayahsByPage.putIfAbsent(page, () => []).add(
            QuranAyahItem(
              surahNumber: sNum,
              surahName: sName,
              numberInSurah: numInSurah,
              text: text,
            ),
          );
      juzByPage.putIfAbsent(page, () => juz);
      revTypeByPage.putIfAbsent(page, () => revType);

      final listNames = surahsOnPageMap.putIfAbsent(page, () => []);
      if (!listNames.contains(sName)) {
        listNames.add(sName);
      }
    }
  }

  final sortedPages = ayahsByPage.keys.toList()..sort();
  final List<QuranPost> posts = [];

  for (final p in sortedPages) {
    final list = ayahsByPage[p]!;
    final first = list.first;
    final last = list.last;
    posts.add(
      QuranPost(
        id: 'page_$p',
        surahNumber: first.surahNumber,
        surahName: first.surahName,
        surahsOnPage: surahsOnPageMap[p] ?? [first.surahName],
        revelationType: revTypeByPage[p] ?? 'مكية',
        juzNumber: juzByPage[p] ?? 1,
        pageNumber: p,
        fromAyah: first.numberInSurah,
        toAyah: last.numberInSurah,
        ayahs: list,
      ),
    );
  }

  final sortedIndex = indexMap.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));

  return _ParsedQuranPayload(posts: posts, surahIndex: sortedIndex);
}

class QuranFeedPage extends StatefulWidget {
  const QuranFeedPage({super.key});
  static final ValueNotifier<int> openNextUnreadTick = ValueNotifier<int>(0);
  static void requestOpenNextUnreadPost() => openNextUnreadTick.value++;

  @override
  State<QuranFeedPage> createState() => _QuranFeedPageState();
}

class _QuranFeedPageState extends State<QuranFeedPage>
    with WidgetsBindingObserver {
  static const fbBlue = Color(0xFF1877F2);
  static const fbRed = Color(0xFFE41E3F);
  static const fbBg = Color(0xFFF0F2F5);
  static const fbTextDark = Color(0xFF050505);
  static const fbTextGrey = Color(0xFF65676B);
  static const fbDivider = Color(0xFFCED0D4);
  static const readCardBorder = Color(0xFF1877F2);
  static const readCardBg = Color(0xFFE7F3FF);
  static const readCardText = Color(0xFF0A3D8F);
  static const String _basmalaText = 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ';

  static const List<String> _rotatingMindAdhkar = [
    'اللهم صل على محمد',
    'سبحان الله وبحمده',
    'سبحان الله العظيم',
    'الله أكبر',
    'الحمد لله',
    'سبحان الله',
    'لا إله إلا أنت سبحانك',
  ];

  final ScrollController _feedScrollController = ScrollController();
  final QuranAudioController _audio = QuranAudioController();
  late final MindDhikrAudioReminder _dhikrAudioReminder;
  final TextEditingController _wordSearchCtrl = TextEditingController();
  final Map<String, GlobalKey> _postCardKeys = {};

  Timer? _mindDhikrTimer;
  int _mindDhikrIndex = 0;
  bool _dhikrAudioEnabled = false;

  List<QuranPost> _allPosts = [];
  List<QuranPost> _displayPosts = [];
  List<MapEntry<int, String>> _surahIndex = const [];
  final Map<int, List<dynamic>> _tafsirCache = {};
  final Map<String, int> _adhkarRemaining = {};
  final Set<String> _readPostIds = {};
  final Map<String, List<String>> _archiveMp3Cache = {};
  int _readSurahsCount = 0;
  int _audioStopGeneration = 0;

  String _prayerCity = 'Cairo';
  String _prayerCountry = 'Egypt';
  Map<String, String> _prayerTimings = const {};
  bool _loadingPrayerTimes = false;
  final Map<String, bool> _prayerReminderEnabled = {
    'Fajr': true,
    'Sunrise': false,
    'Dhuhr': true,
    'Asr': true,
    'Maghrib': true,
    'Isha': true,
  };
  final Map<String, String> _prayerMuezzinIds = {
    'Fajr': 'makkah',
    'Sunrise': 'madinah',
    'Dhuhr': 'madinah',
    'Asr': 'alafasy',
    'Maghrib': 'makkah',
    'Isha': 'abdul_basit',
  };

  List<QuranRadioStation> _radioStations = List.of(fallbackQuranRadioStations);
  bool _loadingRadios = false;
  bool _fetchedRadiosOnce = false;

  QuranReciter _selectedReciter = quranReciters.first;
  int? _pinnedStartSurahNumber;
  int _selectedTopTab = 0;
  bool _showReminderBanner = true;
  bool _showSearchBar = false;
  bool _isIndexSheetOpen = false;
  bool _autoFollowPages = true;

  String _userEmail = '';
  String _userFirstName = 'محمد';
  String _userLastName = '';
  String? _userPhotoBase64;
  ImageProvider? _cachedUserPhotoProvider;

  String? _activePostId;
  int? _activePostIndex;
  int _queueIndexInPost = 0;
  int? _activeAyahNumber;
  String? _activeStoryTitle;
  String? _activeRadioTitle;
  bool _isAdvancingQueue = false;
  bool _isAudioLoading = false;

  late final List<AdhkarGroupSpec> _adhkarGroups = [
    AdhkarGroupSpec(
      prefix: 'morning',
      title: 'أذكار الصباح',
      subtitle: 'حصن اليوم',
      items: customMorningAdhkar,
      accentColor: fbBlue,
      artKind: AdhkarArtKind.morningSun,
    ),
    AdhkarGroupSpec(
      prefix: 'evening',
      title: 'أذكار المساء',
      subtitle: 'سكينة الليل',
      items: customEveningAdhkar,
      accentColor: const Color(0xFF1B5E20),
      artKind: AdhkarArtKind.eveningMoon,
    ),
    AdhkarGroupSpec(
      prefix: 'prayer',
      title: 'أذكار الصلاة',
      subtitle: 'عقب الصلوات المكتوبة',
      items: prayerAdhkar,
      accentColor: fbBlue,
      artKind: AdhkarArtKind.prayerMihrab,
    ),
    AdhkarGroupSpec(
      prefix: 'ride',
      title: 'أذكار ركوب الدابة',
      subtitle: 'ذكر الركوب والتسبيح والتكبير',
      items: rideAdhkar,
      accentColor: const Color(0xFF00695C),
      artKind: AdhkarArtKind.mountTrack,
    ),
    AdhkarGroupSpec(
      prefix: 'leave_home',
      title: 'أذكار الخروج من المنزل',
      subtitle: 'التوكل والاستعاذة عند مغادرة البيت',
      items: leaveHomeAdhkar,
      accentColor: const Color(0xFFEF6C00),
      artKind: AdhkarArtKind.exitDoor,
    ),
    AdhkarGroupSpec(
      prefix: 'enter_home',
      title: 'أذكار دخول المنزل',
      subtitle: 'البسملة والتوكل والسلام على الأهل',
      items: enterHomeAdhkar,
      accentColor: const Color(0xFF2E7D32),
      artKind: AdhkarArtKind.enterHome,
    ),
  ];

  int _computeCurrentMindDhikrIndex() {
    final slot = DateTime.now().millisecondsSinceEpoch ~/
        const Duration(minutes: 10).inMilliseconds;
    return slot % _rotatingMindAdhkar.length;
  }

  void _startMindDhikrRotation() {
    _mindDhikrIndex = _computeCurrentMindDhikrIndex();
    _mindDhikrTimer?.cancel();
    _mindDhikrTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (!mounted) return;
      setState(() {
        _mindDhikrIndex = _computeCurrentMindDhikrIndex();
      });
    });
  }

  Future<void> _syncDhikrReminderState() async {
    await _dhikrAudioReminder.loadAndSync(const Duration(minutes: 10));
    if (!mounted) return;
    setState(() => _dhikrAudioEnabled = _dhikrAudioReminder.isEnabled);
  }

  Future<void> _toggleDhikrAudioReminder() async {
    final next = !_dhikrAudioEnabled;
    if (next) {
      await _stopAudio();
    }
    await _dhikrAudioReminder.setEnabled(next);
    if (!mounted) return;
    setState(() {
      _dhikrAudioEnabled = next;
      if (!next &&
          _activeStoryTitle?.startsWith('تذكير كل 10 دقائق:') == true) {
        _activeStoryTitle = null;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          next
              ? 'تم تفعيل التذكير الصوتي كل 10 دقائق'
              : 'تم إيقاف التذكير الصوتي',
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startMindDhikrRotation();

    _dhikrAudioReminder = MindDhikrAudioReminder(
      player: AudioPlayer(),
      onPhraseChanged: (phrase) {
        if (!mounted) return;
        final idx = _rotatingMindAdhkar.indexOf(phrase);
        setState(() {
          if (idx >= 0) _mindDhikrIndex = idx;
          _activeStoryTitle = 'تذكير كل 10 دقائق: $phrase';
        });
      },
    );
    unawaited(_syncDhikrReminderState());

    _bindAudioCallbacks();

    _audio.player.onPlayerComplete.listen((_) async {
      if (quranAudioHandler == null) {
        await _playNextInPostQueue();
      }
    });

    _initAdhkarCounters();
    unawaited(_loadSavedAdhkarCounters());
    unawaited(_loadPrayerSettingsAndTimings());
    _loadUserSession();
    _loadQuran();
  }

  @override
  void dispose() {
    _mindDhikrTimer?.cancel();
    unawaited(_dhikrAudioReminder.dispose());
    WidgetsBinding.instance.removeObserver(this);
    _feedScrollController.dispose();
    _wordSearchCtrl.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<T?> _showFacebookCenterDialog<T>({
    required String title,
    required IconData icon,
    required WidgetBuilder bodyBuilder,
    String? subtitle,
    List<Widget>? headerActions,
    double maxWidth = 560,
    double maxHeightFactor = 0.85,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: title,
      barrierColor: const Color(0xFF050505).withValues(alpha: 0.52),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (ctx, _, __) {
        final media = MediaQuery.of(ctx);
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxWidth,
                    maxHeight: media.size.height * maxHeightFactor,
                  ),
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFD8DADF)),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF050505).withValues(alpha: 0.18),
                          blurRadius: 28,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF1877F2), Color(0xFF166FE5)],
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  icon,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    if (subtitle != null)
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.88,
                                          ),
                                          fontSize: 11.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (headerActions != null) ...headerActions,
                              IconButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.16),
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(Icons.close, size: 20),
                              ),
                            ],
                          ),
                        ),
                        Flexible(child: bodyBuilder(ctx)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  GlobalKey _keyForPost(String postId) {
    return _postCardKeys.putIfAbsent(postId, () => GlobalKey());
  }

  void _bindAudioCallbacks() {
    quranAudioHandler?.onSkipNextCallback = () => _playNextPost();
    quranAudioHandler?.onSkipPreviousCallback = () => _playPreviousPost();
    quranAudioHandler?.onStopCallback = () => unawaited(_stopAudio());
    quranAudioHandler?.onTrackCompletedCallback = () => _playNextInPostQueue();
  }

  Future<void> _loadPrayerSettingsAndTimings() async {
    final prefs = await SharedPreferences.getInstance();
    _prayerCity = prefs.getString('prayer_city') ?? 'Cairo';
    _prayerCountry = prefs.getString('prayer_country') ?? 'Egypt';

    for (final p in prayerKeys) {
      final key = p.$1;
      _prayerReminderEnabled[key] = prefs.getBool('prayer_rem_$key') ??
          (_prayerReminderEnabled[key] ?? true);
      _prayerMuezzinIds[key] = prefs.getString('prayer_muezzin_$key') ??
          (_prayerMuezzinIds[key] ?? 'makkah');
    }
    if (mounted) setState(() {});
    await _fetchPrayerTimings();
  }

  Future<void> _savePrayerSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('prayer_city', _prayerCity);
    await prefs.setString('prayer_country', _prayerCountry);
    for (final p in prayerKeys) {
      final key = p.$1;
      await prefs.setBool(
        'prayer_rem_$key',
        _prayerReminderEnabled[key] ?? true,
      );
      await prefs.setString(
        'prayer_muezzin_$key',
        _prayerMuezzinIds[key] ?? 'makkah',
      );
    }
  }

  Future<void> _fetchPrayerTimings() async {
    if (_loadingPrayerTimes) return;
    setState(() => _loadingPrayerTimes = true);
    try {
      final uri = Uri.parse(
        'https://api.aladhan.com/v1/timingsByCity'
        '?city=${Uri.encodeComponent(_prayerCity)}'
        '&country=${Uri.encodeComponent(_prayerCountry)}'
        '&method=5',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        final timings =
            Map<String, dynamic>.from(decoded['data']?['timings'] ?? {});
        if (mounted) {
          setState(() {
            _prayerTimings = {
              for (final entry in timings.entries)
                entry.key: entry.value.toString().split(' ').first,
            };
          });
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingPrayerTimes = false);
    }
  }

  MuezzinVoice _muezzinForPrayer(String prayerKey) {
    final id = _prayerMuezzinIds[prayerKey] ?? 'makkah';
    return muezzinVoices.firstWhere(
      (m) => m.id == id,
      orElse: () => muezzinVoices.first,
    );
  }

  Future<void> _previewMuezzin(String prayerLabel, MuezzinVoice voice) async {
    _isAdvancingQueue = false;
    _bindAudioCallbacks();
    setState(() {
      _activePostId = null;
      _activePostIndex = null;
      _activeStoryTitle = 'أذان $prayerLabel • ${voice.nameAr}';
      _activeRadioTitle = null;
      _isAudioLoading = true;
    });
    try {
      await _audio
          .playMedia(
            url: voice.sampleUrl,
            title: 'أذان $prayerLabel',
            artist: voice.nameAr,
          )
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() => _isAudioLoading = false);
    } catch (e) {
      unawaited(_stopAudio());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تشغيل صوت المؤذن: $e')),
      );
    }
  }

  void _openPrayerTimesDialog() {
    if (_prayerTimings.isEmpty && !_loadingPrayerTimes) {
      unawaited(_fetchPrayerTimings());
    }
    final cityCtrl = TextEditingController(text: _prayerCity);
    final countryCtrl = TextEditingController(text: _prayerCountry);

    _showFacebookCenterDialog<void>(
      title: 'مواقيت الصلاة والتذكيرات',
      subtitle: '$_prayerCity، $_prayerCountry • مؤذن مستقل لكل صلاة',
      icon: Icons.access_time_filled_rounded,
      maxWidth: 580,
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: cityCtrl,
                      decoration: const InputDecoration(
                        labelText: 'المدينة',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: countryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'الدولة',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: fbBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () async {
                      _prayerCity = cityCtrl.text.trim().isEmpty
                          ? 'Cairo'
                          : cityCtrl.text.trim();
                      _prayerCountry = countryCtrl.text.trim().isEmpty
                          ? 'Egypt'
                          : countryCtrl.text.trim();
                      await _savePrayerSettings();
                      await _fetchPrayerTimings();
                      setModalState(() {});
                    },
                    child: _loadingPrayerTimes
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('تحديث'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final p in prayerKeys) ...[
                Builder(builder: (_) {
                  final key = p.$1;
                  final label = p.$2;
                  final time = _prayerTimings[key] ?? '--:--';
                  final enabled = _prayerReminderEnabled[key] ?? false;
                  final voice = _muezzinForPrayer(key);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: enabled
                          ? const Color(0xFFF7F9FC)
                          : const Color(0xFFF0F2F5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: enabled
                            ? fbBlue.withValues(alpha: 0.35)
                            : fbDivider,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: fbTextDark,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7F3FF),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                time,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: fbBlue,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Switch(
                              value: enabled,
                              activeTrackColor: fbBlue,
                              onChanged: (val) async {
                                setState(() => _prayerReminderEnabled[key] = val);
                                await _savePrayerSettings();
                                setModalState(() {});
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                value: voice.id,
                                isDense: true,
                                decoration: const InputDecoration(
                                  labelText: 'صوت المؤذن',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  border: OutlineInputBorder(),
                                ),
                                items: [
                                  for (final m in muezzinVoices)
                                    DropdownMenuItem(
                                      value: m.id,
                                      child: Text(
                                        m.nameAr,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                ],
                                onChanged: (val) async {
                                  if (val == null) return;
                                  setState(() => _prayerMuezzinIds[key] = val);
                                  await _savePrayerSettings();
                                  setModalState(() {});
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'معاينة الأذان',
                              onPressed: () =>
                                  unawaited(_previewMuezzin(label, voice)),
                              icon: const Icon(Icons.volume_up_rounded),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _rebuildUserPhotoProvider() {
    if (_userPhotoBase64 == null) {
      _cachedUserPhotoProvider = null;
      return;
    }
    try {
      _cachedUserPhotoProvider = MemoryImage(base64Decode(_userPhotoBase64!));
    } catch (_) {
      _cachedUserPhotoProvider = null;
    }
  }

  Future<void> _loadUserSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _userEmail = prefs.getString('user_email') ??
          prefs.getString('auth_saved_email_v1') ??
          '';
      _userFirstName = prefs.getString('user_first_name') ?? 'محمد';
      _userLastName = prefs.getString('user_last_name') ?? '';
      _userPhotoBase64 = prefs.getString('user_photo_base64');
      _rebuildUserPhotoProvider();
    });
  }

  Future<void> _saveUserProfile(
    String first,
    String last,
    String email,
    String? photoB64,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_first_name', first);
    await prefs.setString('user_last_name', last);
    await prefs.setString('user_email', email);
    if (photoB64 != null) {
      await prefs.setString('user_photo_base64', photoB64);
    }
    setState(() {
      _userFirstName = first;
      _userLastName = last;
      _userEmail = email;
      if (photoB64 != null) _userPhotoBase64 = photoB64;
      _rebuildUserPhotoProvider();
    });
  }

  void _initAdhkarCounters() {
    for (final group in _adhkarGroups) {
      for (int i = 0; i < group.items.length; i++) {
        _adhkarRemaining.putIfAbsent(
          '${group.prefix}_$i',
          () => group.items[i].targetCount,
        );
      }
    }
  }

  Future<void> _loadSavedAdhkarCounters() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('adhkar_remaining_v1');
    if (raw == null) return;
    try {
      final decoded = Map<String, dynamic>.from(json.decode(raw) as Map);
      if (!mounted) return;
      setState(() {
        decoded.forEach((key, value) {
          if (value is int) _adhkarRemaining[key] = value;
        });
      });
    } catch (_) {}
  }

  Future<void> _persistAdhkarCounters() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('adhkar_remaining_v1', json.encode(_adhkarRemaining));
  }

  void _recomputeReadSurahsCount() {
    final surahSet = <String>{};
    for (final post in _allPosts) {
      if (!_readPostIds.contains(post.id)) continue;
      for (final surah in post.surahsOnPage) {
        final clean = surah.trim();
        if (clean.isNotEmpty) surahSet.add(clean);
      }
    }
    _readSurahsCount = surahSet.length;
  }

  ({
    int pagesCount,
    int juzCount,
    List<String> surahs,
    List<QuranPost> readPosts,
  }) _computeReadingStats() {
    final readPosts = _allPosts
        .where((post) => _readPostIds.contains(post.id))
        .toList()
      ..sort((a, b) => a.pageNumber.compareTo(b.pageNumber));

    final juzSet = <int>{};
    final surahSet = <String>{};

    for (final post in readPosts) {
      juzSet.add(post.juzNumber);
      for (final surah in post.surahsOnPage) {
        final clean = surah.trim();
        if (clean.isNotEmpty) surahSet.add(clean);
      }
    }

    return (
      pagesCount: readPosts.length,
      juzCount: juzSet.length,
      surahs: surahSet.toList(),
      readPosts: readPosts,
    );
  }

  void _scrollToPageNumber(int pageNumber, {bool forceFollow = true}) {
    if (!mounted) return;
    if (forceFollow && !_autoFollowPages) {
      setState(() => _autoFollowPages = true);
    }

    final idx = _displayPosts.indexWhere((p) => p.pageNumber == pageNumber);
    if (idx >= 0) {
      _scrollToPostIndex(idx);
      return;
    }

    if (_pinnedStartSurahNumber != null ||
        _wordSearchCtrl.text.trim().isNotEmpty) {
      setState(() {
        _pinnedStartSurahNumber = null;
        _wordSearchCtrl.clear();
      });
      _applyFeedOrderAndSearch();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final fallbackIdx =
            _displayPosts.indexWhere((p) => p.pageNumber == pageNumber);
        if (fallbackIdx >= 0) {
          _scrollToPostIndex(fallbackIdx);
        }
      });
    }
  }

  void _openReadStatsSheet() {
    final stats = _computeReadingStats();

    _showFacebookCenterDialog<void>(
      title: 'ملخص القراءة',
      subtitle: 'اضغط على أي صفحة للانتقال إلى الصفحة التالية',
      icon: Icons.notifications_active_rounded,
      bodyBuilder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _StatBox(
                    label: 'السور المقروءة',
                    value: '${stats.surahs.length}',
                    color: fbBlue,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatBox(
                    label: 'عدد الصفحات',
                    value: '${stats.pagesCount}',
                    color: readCardBorder,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatBox(
                    label: 'عدد الأجزاء',
                    value: '${stats.juzCount}',
                    color: const Color(0xFF0A3D8F),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'السور التي تمت قراءتها:',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: fbTextDark,
              ),
            ),
            const SizedBox(height: 8),
            if (stats.surahs.isEmpty)
              const Expanded(
                child: Center(
                  child: Text(
                    'لم يتم تحديد أي صفحة كـ "قرئت" بعد.',
                    style: TextStyle(color: fbTextGrey),
                  ),
                ),
              )
            else ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in stats.surahs)
                    Chip(
                      label: Text(
                        s,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: readCardText,
                        ),
                      ),
                      backgroundColor: readCardBg,
                      side: const BorderSide(color: readCardBorder),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: fbDivider),
              Expanded(
                child: ListView.separated(
                  itemCount: stats.readPosts.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = stats.readPosts[i];
                    final isLastRead = i == stats.readPosts.length - 1;
                    final nextPage = p.pageNumber + 1;
                    final hasNextPage =
                        _allPosts.any((post) => post.pageNumber == nextPage);

                    return ListTile(
                      dense: true,
                      tileColor: isLastRead ? readCardBg : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading: Icon(
                        Icons.check_circle_rounded,
                        color: isLastRead ? fbBlue : readCardBorder,
                      ),
                      title: Text(
                        'صفحة ${p.pageNumber} • ${p.surahsOnPage.join('، ')}',
                        style: TextStyle(
                          fontWeight:
                              isLastRead ? FontWeight.w900 : FontWeight.w700,
                          color: isLastRead ? readCardText : fbTextDark,
                        ),
                      ),
                      subtitle: Text(
                        hasNextPage
                            ? 'الجزء ${p.juzNumber} • اضغط لاستكمال صفحة $nextPage'
                            : 'الجزء ${p.juzNumber} • نهاية المصحف',
                      ),
                      trailing: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 16,
                        color: isLastRead ? fbBlue : fbTextGrey,
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        if (hasNextPage) {
                          _scrollToPageNumber(nextPage);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('ما شاء الله، لقد أتممت صفحات المصحف.'),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openAppAboutSheet() {
    const email = 'moharady2006@gmail.com';

    _showFacebookCenterDialog<void>(
      title: 'عن تطبيق Facequran',
      subtitle: 'صدقة جارية ومجانية',
      icon: Icons.info_outline_rounded,
      bodyBuilder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 165,
                width: double.infinity,
                child: Image.asset(
                  'lib/assets/app_logo.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) {
                    if (_cachedUserPhotoProvider != null) {
                      return Image(
                        image: _cachedUserPhotoProvider!,
                        fit: BoxFit.cover,
                      );
                    }
                    return Container(
                      color: const Color(0xFFE7F3FF),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.menu_book_rounded,
                        size: 56,
                        color: fbBlue,
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F9FC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: fbDivider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'هذا التطبيق (Facequran) تطبيق مجاني خالص لوجه الله تعالى، ومسموح لجميع المسلمين استخدامه ونشره والانتفاع به.',
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.8,
                      fontWeight: FontWeight.w700,
                      color: fbTextDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(color: fbDivider),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Icon(
                        Icons.volunteer_activism_outlined,
                        size: 18,
                        color: readCardBorder,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تصميم وتطوير: العبد الفقير إلى الله محمد راضي أحمد',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: readCardText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'ومن يريد اقتراح إضافة أو تعديل فليراسلنا على البريد الإلكتروني:',
                    style: TextStyle(
                      fontSize: 13,
                      color: fbTextGrey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: fbBlue.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.email_outlined,
                          size: 18,
                          color: fbBlue,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: SelectableText(
                            email,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: fbBlue,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'نسخ البريد الإلكتروني',
                          icon: const Icon(
                            Icons.copy_rounded,
                            size: 19,
                            color: fbBlue,
                          ),
                          onPressed: () async {
                            await Clipboard.setData(
                              const ClipboardData(text: email),
                            );
                            if (!ctx.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ البريد الإلكتروني'),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openProfileDialog() {
    final firstCtrl = TextEditingController(text: _userFirstName);
    final lastCtrl = TextEditingController(text: _userLastName);
    final emailCtrl = TextEditingController(text: _userEmail);
    String? tempPhotoB64 = _userPhotoBase64;

    _showFacebookCenterDialog<void>(
      title: 'معلومات تسجيل بياناتي',
      subtitle: 'الملف الشخصي في Facequran',
      icon: Icons.person_outline_rounded,
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          ImageProvider? imageProvider;
          if (tempPhotoB64 != null) {
            try {
              imageProvider = MemoryImage(base64Decode(tempPhotoB64!));
            } catch (_) {}
          }

          Future<void> pickImage() async {
            try {
              final picker = ImagePicker();
              final picked =
                  await picker.pickImage(source: ImageSource.gallery);
              if (picked != null) {
                final bytes = await picked.readAsBytes();
                setModalState(() {
                  tempPhotoB64 = base64Encode(bytes);
                });
              }
            } catch (e) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: Text('تعذر اختيار الصورة: $e')),
              );
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 46,
                          backgroundColor: const Color(0xFFE7F3FF),
                          backgroundImage: imageProvider,
                          child: imageProvider == null
                              ? const Icon(
                                  Icons.person,
                                  size: 44,
                                  color: fbBlue,
                                )
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: InkWell(
                            onTap: pickImage,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: fbBlue,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.camera_alt,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: firstCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الاسم الأول',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: lastCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم العائلة',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: fbBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () async {
                      final f = firstCtrl.text.trim();
                      final l = lastCtrl.text.trim();
                      final e = emailCtrl.text.trim();
                      if (f.isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('الرجاء إدخال الاسم الأول'),
                          ),
                        );
                        return;
                      }
                      await _saveUserProfile(f, l, e, tempPhotoB64);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تم حفظ بيانات الحساب بنجاح'),
                        ),
                      );
                    },
                    child: const Text(
                      'حفظ التعديلات',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final nextIndex = _computeCurrentMindDhikrIndex();
      if (nextIndex != _mindDhikrIndex) {
        setState(() => _mindDhikrIndex = nextIndex);
      }
    }
  }

  Future<void> _fetchLiveRadioStations() async {
    if (_loadingRadios) return;
    _fetchedRadiosOnce = true;
    setState(() => _loadingRadios = true);
    try {
      final res = await http
          .get(
            Uri.parse('https://www.mp3quran.net/api/v3/radios?language=ar'),
            headers: const {'User-Agent': 'Facequran/1.0'},
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        final radios = (decoded['radios'] as List? ?? const [])
            .map((item) {
              final map = item as Map<String, dynamic>;
              final url = (map['url'] ?? '').toString().trim();
              final name = (map['name'] ?? '').toString().trim();
              if (!_isValidStreamUrl(url) || name.isEmpty) return null;
              return QuranRadioStation(
                name: name,
                reciter: 'بث مباشر • MP3Quran',
                streamUrls: [url],
              );
            })
            .whereType<QuranRadioStation>()
            .toList();

        if (radios.isNotEmpty && mounted) {
          final seenUrls = <String>{};
          final merged = <QuranRadioStation>[
            for (final s in fallbackQuranRadioStations)
              if (seenUrls.add(s.streamUrl)) s,
            for (final r in radios)
              if (seenUrls.add(r.streamUrl)) r,
          ];
          setState(() => _radioStations = merged);
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingRadios = false);
    }
  }

  Future<void> _playRadioStation(QuranRadioStation station) async {
    _isAdvancingQueue = false;
    _bindAudioCallbacks();

    final validUrls = station.streamUrls.where(_isValidStreamUrl).toList();
    if (validUrls.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يوجد رابط بث صالح لهذه المحطة.')),
      );
      return;
    }

    setState(() {
      _activePostId = null;
      _activePostIndex = null;
      _activeAyahNumber = null;
      _activeStoryTitle = null;
      _activeRadioTitle = station.name;
      _isAudioLoading = true;
    });

    for (int i = 0; i < validUrls.length; i++) {
      if (!mounted || _activeRadioTitle == null) return;
      final url = validUrls[i];
      try {
        await _audio
            .playMedia(
              url: url,
              title: station.name,
              artist: station.reciter,
            )
            .timeout(const Duration(seconds: 10));

        if (!mounted) return;
        setState(() => _isAudioLoading = false);
        return;
      } catch (_) {}
    }

    unawaited(_stopAudio());
    if (!mounted) return;
    final fallbackUrl = station.officialPageUrl ?? validUrls.first;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تعذر تشغيل ${station.name} داخل المشغل.'),
        action: SnackBarAction(
          label: 'نسخ الرابط',
          onPressed: () {
            unawaited(Clipboard.setData(ClipboardData(text: fallbackUrl)));
          },
        ),
      ),
    );
  }

  void _openQuranRadioSheet() {
    if (!_fetchedRadiosOnce) {
      unawaited(_fetchLiveRadioStations());
    }

    _showFacebookCenterDialog<void>(
      title: 'إذاعة القرآن الكريم',
      subtitle: 'بث مباشر مع روابط احتياطية',
      icon: Icons.radio_rounded,
      headerActions: [
        IconButton(
          tooltip: 'تحديث المحطات',
          onPressed:
              _loadingRadios ? null : () => unawaited(_fetchLiveRadioStations()),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.16),
            foregroundColor: Colors.white,
          ),
          icon: _loadingRadios
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.refresh, size: 20),
        ),
      ],
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: _radioStations.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final station = _radioStations[i];
            final isPlaying = _activeRadioTitle == station.name;
            return Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isPlaying ? fbBlue : const Color(0xFFD8DADF),
                ),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      isPlaying ? fbBlue : const Color(0xFFE7F3FF),
                  child: Icon(
                    isPlaying
                        ? Icons.volume_up_rounded
                        : Icons.radio_rounded,
                    color: isPlaying ? Colors.white : fbBlue,
                  ),
                ),
                title: Text(
                  station.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(station.reciter),
                trailing: IconButton(
                  icon: Icon(
                    isPlaying ? Icons.stop_circle : Icons.play_circle_fill,
                    color: isPlaying ? Colors.red : fbBlue,
                  ),
                  onPressed: () {
                    if (isPlaying) {
                      unawaited(_stopAudio());
                    } else {
                      unawaited(_playRadioStation(station));
                    }
                    setModalState(() {});
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _playProphetStoryAudio(ProphetStoryAudio story) async {
    String url = story.audioUrl.trim();

    if (url.isEmpty && story.hasArchiveSource) {
      final id = story.archiveIdentifier.trim();
      List<String>? mp3Files = _archiveMp3Cache[id];

      if (mp3Files == null) {
        try {
          final res = await http
              .get(
                Uri.parse('https://archive.org/metadata/$id/files'),
                headers: const {'User-Agent': 'Facequran/1.0'},
              )
              .timeout(const Duration(seconds: 12));

          if (res.statusCode == 200) {
            final list =
                (json.decode(res.body)['result'] as List? ?? const []);
            mp3Files = list
                .map((item) => (item['name'] ?? '').toString())
                .where((name) => name.toLowerCase().endsWith('.mp3'))
                .toList()
              ..sort();
            _archiveMp3Cache[id] = mp3Files;
          }
        } catch (_) {
          mp3Files = null;
        }
      }

      if (mp3Files != null && mp3Files.isNotEmpty) {
        final safeIndex = story.trackIndex.clamp(0, mp3Files.length - 1);
        final chosen = mp3Files[safeIndex];
        url = 'https://archive.org/download/$id/${Uri.encodeComponent(chosen)}';
      }
    }

    if (url.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تعذر الوصول لملف صوتي لحلقة ${story.prophetName} (تحقق من الاتصال أو Archive.org).',
          ),
        ),
      );
      return;
    }

    _isAdvancingQueue = false;
    _bindAudioCallbacks();
    setState(() {
      _activePostId = null;
      _activePostIndex = null;
      _activeAyahNumber = null;
      _activeRadioTitle = null;
      _activeStoryTitle = story.prophetName;
      _isAudioLoading = true;
    });

    try {
      await _audio.playMedia(
        url: url,
        title: story.prophetName,
        artist: '${story.narratorName} • ${story.sourceName}',
      );
      if (!mounted) return;
      setState(() => _isAudioLoading = false);
    } catch (e) {
      unawaited(_stopAudio());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل تشغيل الحلقة: $e')),
      );
    }
  }

  void _openProphetStoriesSheet() {
    final stories = [...prophetStoriesAudio]
      ..sort((a, b) => a.order.compareTo(b.order));

    _showFacebookCenterDialog<void>(
      title: 'قصص الأنبياء صوتياً',
      subtitle: 'استماع وتدبر',
      icon: Icons.headphones_rounded,
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: stories.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final story = stories[i];
            final isPlaying = _activeStoryTitle == story.prophetName;
            return Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: isPlaying ? fbBlue : const Color(0xFFD8DADF),
                ),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      isPlaying ? fbBlue : const Color(0xFFE7F3FF),
                  child: Icon(
                    isPlaying
                        ? Icons.volume_up_rounded
                        : Icons.play_arrow_rounded,
                    color: isPlaying ? Colors.white : fbBlue,
                  ),
                ),
                title: Text(
                  story.prophetName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${story.episodeTitle}\n${story.summary}\n${story.narratorName} • ${story.sourceName}',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  icon: Icon(
                    isPlaying ? Icons.stop_circle : Icons.headphones,
                    color: isPlaying
                        ? Colors.red
                        : (story.isPlayable ? fbBlue : Colors.grey),
                  ),
                  onPressed: () {
                    if (isPlaying) {
                      unawaited(_stopAudio());
                    } else {
                      unawaited(_playProphetStoryAudio(story));
                    }
                    setModalState(() {});
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openAdhkarPickerSheet() {
    _showFacebookCenterDialog<void>(
      title: 'جميع الأذكار',
      subtitle: 'حصن المسلم اليومي',
      icon: Icons.auto_stories_rounded,
      bodyBuilder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: _adhkarGroups.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final group = _adhkarGroups[i];
            final completed = List.generate(group.items.length, (idx) {
              final rem = _adhkarRemaining['${group.prefix}_$idx'] ??
                  group.items[idx].targetCount;
              return rem == 0 ? 1 : 0;
            }).fold(0, (a, b) => a + b);

            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                Navigator.pop(ctx);
                _openAdhkarStory(group);
              },
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F9FC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: group.accentColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    AdhkarIllustrationBadge(
                      kind: group.artKind,
                      accentColor: group.accentColor,
                      size: 54,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.title,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: fbTextDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            group.subtitle,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: fbTextGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: group.accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$completed/${group.items.length}',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: group.accentColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openAdhkarStory(AdhkarGroupSpec group) {
    final items = group.items;
    final completedInitial = List.generate(items.length, (i) {
      final rem =
          _adhkarRemaining['${group.prefix}_$i'] ?? items[i].targetCount;
      return rem == 0 ? 1 : 0;
    }).fold(0, (a, b) => a + b);

    _showFacebookCenterDialog<void>(
      title: group.title,
      subtitle: '${group.subtitle} • $completedInitial/${items.length}',
      icon: Icons.auto_stories_rounded,
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    AdhkarIllustrationBadge(
                      kind: group.artKind,
                      accentColor: group.accentColor,
                      size: 42,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        group.subtitle,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: group.accentColor,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          for (int i = 0; i < items.length; i++) {
                            _adhkarRemaining['${group.prefix}_$i'] =
                                items[i].targetCount;
                          }
                        });
                        unawaited(_persistAdhkarCounters());
                        setModalState(() {});
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('إعادة'),
                    ),
                  ],
                ),
                const Divider(color: fbDivider),
                Expanded(
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final item = items[i];
                      final key = '${group.prefix}_$i';
                      final rem = _adhkarRemaining[key] ?? item.targetCount;
                      final isDone = rem == 0;

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDone ? readCardBg : const Color(0xFFF7F9FC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDone
                                ? readCardBorder
                                : group.accentColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${item.title} • ${item.countLabel}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDone
                                    ? readCardBorder
                                    : group.accentColor,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.text,
                              style: const TextStyle(
                                fontSize: 17,
                                height: 1.85,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: ElevatedButton(
                                onPressed: isDone
                                    ? null
                                    : () {
                                        setState(() {
                                          _adhkarRemaining[key] = rem - 1;
                                        });
                                        unawaited(_persistAdhkarCounters());
                                        setModalState(() {});
                                      },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isDone
                                      ? readCardBorder
                                      : group.accentColor,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  isDone ? '0' : '$rem',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _loadQuran() async {
    final rawJson = await rootBundle.loadString('lib/assets/quran_uthmani.json');
    final parsed = await compute(_parseQuranJsonInBackground, rawJson);

    if (!mounted) return;
    setState(() {
      _allPosts = parsed.posts;
      _surahIndex = parsed.surahIndex;
      _recomputeReadSurahsCount();
    });
    _applyFeedOrderAndSearch();
  }

  List<QuranPost> _buildOrderedFeedPosts(List<QuranPost> baseList) {
    final pinned = _pinnedStartSurahNumber;
    if (pinned == null) return baseList;
    final firstIndex = baseList.indexWhere((p) => p.surahNumber == pinned);
    if (firstIndex <= 0) return baseList;
    return [
      ...baseList.sublist(firstIndex),
      ...baseList.sublist(0, firstIndex),
    ];
  }

  void _applyFeedOrderAndSearch() {
    final q = _normalizeArabic(_wordSearchCtrl.text.trim());
    var list = _allPosts;
    if (q.isNotEmpty) {
      list = list.where((p) {
        if (p.surahsOnPage.any((s) => _normalizeArabic(s).contains(q))) {
          return true;
        }
        final combined = p.ayahs.map((x) => x.text).join(' ');
        return _normalizeArabic(combined).contains(q);
      }).toList();
    }
    setState(() => _displayPosts = _buildOrderedFeedPosts(list));
  }

  void _openSurahIndexAndSearch() {
    if (_isIndexSheetOpen || !mounted) return;
    setState(() {
      _showSearchBar = true;
      _isIndexSheetOpen = true;
    });

    _showFacebookCenterDialog<int?>(
      title: 'فهرس المصحف (114 سورة)',
      subtitle: 'اضغط على السهم بجوار السورة للانتقال لصفحة المتابعة',
      icon: Icons.menu_book_rounded,
      headerActions: [
        if (_pinnedStartSurahNumber != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(-1),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Text('الترتيب الأصلي'),
          ),
      ],
      bodyBuilder: (ctx) => _QuranIndexSheet(
        surahIndex: _surahIndex,
        allPosts: _allPosts,
        readPostIds: _readPostIds,
        selectedSurahNumber: _pinnedStartSurahNumber,
        onSelect: (val) => Navigator.of(ctx).pop(val),
        onOpenPage: (pageNumber) {
          Navigator.of(ctx).pop();
          _scrollToPageNumber(pageNumber);
        },
      ),
    ).then((selectedSurah) {
      if (!mounted) return;
      setState(() => _isIndexSheetOpen = false);
      if (selectedSurah != null) {
        _selectSurahFromIndex(selectedSurah == -1 ? null : selectedSurah);
      }
    });
  }

  void _selectSurahFromIndex(int? surahNumber) {
    setState(() => _pinnedStartSurahNumber = surahNumber);
    _applyFeedOrderAndSearch();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_feedScrollController.hasClients) return;
      _feedScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _scrollToNextUnreadPost() {
    final idx = _displayPosts.indexWhere((p) => !_readPostIds.contains(p.id));
    final target = idx >= 0 ? idx : 0;
    _scrollToPostIndex(target);
  }

  void _scrollToPostIndex(int index) {
    if (!_autoFollowPages || !mounted) return;
    if (index < 0 || index >= _displayPosts.length) return;

    final post = _displayPosts[index];
    final key = _postCardKeys[post.id];

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = key?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOutCubic,
          alignment: 0.04,
        );
        return;
      }
      if (_feedScrollController.hasClients) {
        final target = ((index + 2) * 560.0).clamp(
          0.0,
          _feedScrollController.position.maxScrollExtent,
        );
        _feedScrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  Future<void> _stopAudio() async {
    _isAdvancingQueue = false;
    final generation = ++_audioStopGeneration;

    if (mounted) {
      setState(() {
        _activePostId = null;
        _activePostIndex = null;
        _queueIndexInPost = 0;
        _activeAyahNumber = null;
        _activeStoryTitle = null;
        _activeRadioTitle = null;
        _isAudioLoading = false;
      });
    }

    unawaited(
      _audio.stopFast().timeout(
        const Duration(milliseconds: 600),
        onTimeout: () {},
      ),
    );

    if (generation != _audioStopGeneration) return;
  }

  Future<void> _jumpToPostIndex(int targetIndex) async {
    if (targetIndex < 0 || targetIndex >= _displayPosts.length) return;
    final post = _displayPosts[targetIndex];
    if (post.ayahs.isEmpty) return;

    _isAdvancingQueue = true;
    _bindAudioCallbacks();
    setState(() {
      _activeStoryTitle = null;
      _activeRadioTitle = null;
      _activePostId = post.id;
      _activePostIndex = targetIndex;
      _queueIndexInPost = 0;
      _activeAyahNumber = post.ayahs.first.numberInSurah;
      _isAudioLoading = true;
    });

    _scrollToPostIndex(targetIndex);
    await _playCurrentQueuedAyah(post);
  }

  Future<void> _playNextPost() async {
    final idx = _activePostIndex;
    if (idx == null || idx >= _displayPosts.length - 1) return;
    await _jumpToPostIndex(idx + 1);
  }

  Future<void> _playPreviousPost() async {
    final idx = _activePostIndex;
    if (idx == null || idx <= 0) return;
    await _jumpToPostIndex(idx - 1);
  }

  List<QuranReciter> _buildFallbackReciters() {
    final ordered = <QuranReciter>[_selectedReciter];
    for (final id in const ['alafasy', 'minshawi_murattal', 'husary']) {
      final r = quranReciters.firstWhere(
        (x) => x.id == id,
        orElse: () => quranReciters.first,
      );
      if (!ordered.any((x) => x.id == r.id)) ordered.add(r);
    }
    return ordered;
  }

  Future<void> _playCurrentQueuedAyah(QuranPost post) async {
    if (!_isAdvancingQueue || _queueIndexInPost >= post.ayahs.length) return;
    final currentAyah = post.ayahs[_queueIndexInPost];
    for (final reciter in _buildFallbackReciters()) {
      for (final folder in reciter.candidateFolders) {
        if (!_isAdvancingQueue) return;
        try {
          final url = _audio.ayahUrl(
            reciter: reciter,
            surahNumber: currentAyah.surahNumber,
            ayahNumber: currentAyah.numberInSurah,
            folderOverride: folder,
          );
          await _audio
              .playMedia(
                url: url,
                title:
                    '${currentAyah.surahName} • ص ${post.pageNumber} • آية ${currentAyah.numberInSurah}',
                artist: reciter.nameAr,
              )
              .timeout(const Duration(seconds: 7));
          if (!mounted || !_isAdvancingQueue) return;
          setState(() {
            _activeAyahNumber = currentAyah.numberInSurah;
            _isAudioLoading = false;
          });
          return;
        } catch (_) {}
      }
    }
    unawaited(_stopAudio());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تعذر تحميل تلاوة ${currentAyah.surahName} بصوت ${_selectedReciter.nameAr}.',
        ),
      ),
    );
  }

  Future<void> _playNextInPostQueue() async {
    if (!_isAdvancingQueue || _activePostIndex == null) return;
    final currentPost = _displayPosts[_activePostIndex!];
    final nextIdx = _queueIndexInPost + 1;

    if (nextIdx < currentPost.ayahs.length) {
      if (!mounted || !_isAdvancingQueue) return;
      setState(() {
        _queueIndexInPost = nextIdx;
        _activeAyahNumber = currentPost.ayahs[nextIdx].numberInSurah;
        _isAudioLoading = true;
      });
      await _playCurrentQueuedAyah(currentPost);
      return;
    }

    final nextPostIndex = _activePostIndex! + 1;
    if (nextPostIndex < _displayPosts.length) {
      await _jumpToPostIndex(nextPostIndex);
    } else {
      unawaited(_stopAudio());
    }
  }

  Future<void> _showTafsir(QuranPost post) async {
    final surahNumbers = post.ayahs.map((a) => a.surahNumber).toSet().toList();
    for (final sNum in surahNumbers) {
      if (!_tafsirCache.containsKey(sNum)) {
        final res = await http.get(
          Uri.parse('https://api.alquran.cloud/v1/surah/$sNum/ar.muyassar'),
        );
        if (res.statusCode == 200) {
          _tafsirCache[sNum] = json.decode(res.body)['data']['ayahs'] as List;
        }
      }
    }

    if (!mounted) return;
    _showFacebookCenterDialog<void>(
      title: 'التفسير الميسر',
      subtitle: 'صفحة ${post.pageNumber} • الجزء ${post.juzNumber}',
      icon: Icons.chat_bubble_outline_rounded,
      bodyBuilder: (_) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final a in post.ayahs)
            if (_tafsirCache[a.surahNumber] != null &&
                a.numberInSurah - 1 < _tafsirCache[a.surahNumber]!.length)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${_formatSurahTitleOnce(a.surahName)} (${a.numberInSurah}): ${_tafsirCache[a.surahNumber]![a.numberInSurah - 1]['text']}',
                  style: const TextStyle(fontSize: 15.5, height: 1.7),
                ),
              ),
        ],
      ),
    );
  }

  void _openReciterCenterDialog(QuranPost post, int postIndex) {
    _showFacebookCenterDialog<void>(
      title: 'اختر القارئ للتلاوة',
      subtitle: '${_formatSurahTitleOnce(post.surahName)} • صفحة ${post.pageNumber}',
      icon: Icons.record_voice_over_rounded,
      maxWidth: 460,
      bodyBuilder: (ctx) => ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: quranReciters.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final r = quranReciters[i];
          final selected = _selectedReciter.id == r.id;
          return ListTile(
            selected: selected,
            selectedTileColor: const Color(0xFFE7F3FF),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            leading: Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? fbBlue : fbTextGrey,
            ),
            title: Text(
              r.nameAr,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                color: fbTextDark,
              ),
            ),
            onTap: () {
              Navigator.of(ctx).pop();
              setState(() => _selectedReciter = r);
              if (_activePostId == post.id && _isAdvancingQueue) {
                unawaited(_playCurrentQueuedAyah(post));
              } else {
                unawaited(_jumpToPostIndex(postIndex));
              }
            },
          );
        },
      ),
    );
  }

  String _stripLeadingBasmala(String text) {
    final normTarget = _normalizeArabic(_basmalaText);
    final trimmed = text.trim();
    if (trimmed.isEmpty) return trimmed;

    final words = trimmed.split(RegExp(r'\s+'));
    if (words.length >= 4) {
      final firstFourNorm = _normalizeArabic(words.take(4).join(' '));
      if (firstFourNorm == normTarget) {
        return words.skip(4).join(' ').trim();
      }
    }
    return trimmed;
  }

  Widget _buildCenteredSurahBanner({
    required int surahNumber,
    required String surahName,
    required double bannerWidth,
  }) {
    final showBasmala = surahNumber != 9 && surahNumber != 1;

    return SizedBox(
      width: bannerWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF6F9F7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFF2E7D32).withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              _formatSurahTitleOnce(surahName),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                color: Color(0xFF1B5E20),
              ),
            ),
          ),
          if (showBasmala)
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 10),
              child: Text(
                _basmalaText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20.5,
                  fontWeight: FontWeight.w800,
                  color: fbTextDark,
                  fontFamily: 'Cairo',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMushafPageBody(
    QuranPost post,
    bool isPlaying,
    bool isRead,
    double bannerWidth,
  ) {
    final spans = <InlineSpan>[];
    for (int i = 0; i < post.ayahs.length; i++) {
      final ayah = post.ayahs[i];
      final isCurrentAyah = isPlaying && _queueIndexInPost == i;

      final isSurahStart = i == 0
          ? ayah.numberInSurah == 1
          : post.ayahs[i - 1].surahNumber != ayah.surahNumber;

      if (isSurahStart) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _buildCenteredSurahBanner(
              surahNumber: ayah.surahNumber,
              surahName: ayah.surahName,
              bannerWidth: bannerWidth,
            ),
          ),
        );
      }

      final displayAyahText = (ayah.numberInSurah == 1 && ayah.surahNumber != 1)
          ? _stripLeadingBasmala(ayah.text)
          : ayah.text;

      spans.add(
        TextSpan(
          text: '$displayAyahText ',
          style: TextStyle(
            backgroundColor: isCurrentAyah ? const Color(0xFFDDEFD8) : null,
          ),
        ),
      );
      spans.add(
        TextSpan(
          text: '﴿${toArabicIndicNumbers(ayah.numberInSurah)}﴾ ',
          style: const TextStyle(
            color: Color(0xFF2E7D32),
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
        ),
      );
    }

    final uniqueSurahLabels = post.surahsOnPage
        .map(_formatSurahTitleOnce)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      decoration: BoxDecoration(
        color: isRead ? readCardBg : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isRead ? fbBlue : fbDivider,
          width: isRead ? 1.6 : 0.9,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isRead ? const Color(0xFFD6E9FF) : const Color(0xFFF7F8FA),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
              border: Border(
                bottom: BorderSide(
                  color: isRead ? fbBlue.withValues(alpha: 0.4) : fbDivider,
                  width: 0.7,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    uniqueSurahLabels.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: isRead ? readCardText : fbTextDark,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'الجزء ${toArabicIndicNumbers(post.juzNumber)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isRead ? fbBlue : fbTextGrey,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: RichText(
              textAlign: TextAlign.justify,
              textDirection: TextDirection.rtl,
              text: TextSpan(
                style: TextStyle(
                  fontSize: 21.5,
                  height: 2.05,
                  color: isRead ? readCardText : fbTextDark,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Cairo',
                ),
                children: spans,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              color: isRead ? const Color(0xFFD6E9FF) : Colors.transparent,
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(11)),
              border: Border(
                top: BorderSide(
                  color: isRead ? fbBlue.withValues(alpha: 0.4) : fbDivider,
                  width: 0.7,
                ),
              ),
            ),
            child: Center(
              child: Text(
                '${post.pageNumber}',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: isRead ? fbBlue : fbTextGrey,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopNavTabs() {
    final tabs = [
      (Icons.home_rounded, 0),
      (Icons.ondemand_video_rounded, 1),
      (Icons.group_rounded, 2),
      (Icons.access_time_filled_rounded, 6),
      (Icons.person_pin_rounded, 3),
      (Icons.notifications_rounded, 4),
      (Icons.menu_rounded, 5),
    ];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          for (final t in tabs)
            Expanded(
              child: InkWell(
                onTap: () {
                  setState(() => _selectedTopTab = t.$2);
                  if (t.$2 == 0) {
                    if (_feedScrollController.hasClients) {
                      _feedScrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      );
                    }
                  } else if (t.$2 == 1) {
                    _openProphetStoriesSheet();
                  } else if (t.$2 == 2) {
                    _openAdhkarPickerSheet();
                  } else if (t.$2 == 6) {
                    _openPrayerTimesDialog();
                  } else if (t.$2 == 3) {
                    _openProfileDialog();
                  } else if (t.$2 == 4) {
                    _openReadStatsSheet();
                  } else if (t.$2 == 5) {
                    _openAppAboutSheet();
                  }
                },
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: _selectedTopTab == t.$2
                            ? fbBlue
                            : Colors.transparent,
                        width: 2.8,
                      ),
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        t.$1,
                        size: 24,
                        color: _selectedTopTab == t.$2
                            ? fbBlue
                            : const Color(0xFF65676B),
                      ),
                      if (t.$2 == 4 && _readSurahsCount > 0)
                        Positioned(
                          top: -5,
                          left: -8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: fbRed,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white,
                                width: 1.2,
                              ),
                            ),
                            child: Text(
                              '$_readSurahsCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStoriesTray() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            _buildCreateStoryCard(),
            const SizedBox(width: 8),
            _buildStoryItemCard(
              title: 'أذكار الصباح',
              subtitle: 'حصن اليوم',
              avatarIcon: Icons.wb_sunny_rounded,
              accentColor: fbBlue,
              onTap: () => _openAdhkarStory(_adhkarGroups[0]),
            ),
            const SizedBox(width: 8),
            _buildStoryItemCard(
              title: 'أذكار المساء',
              subtitle: 'سكينة الليل',
              avatarIcon: Icons.nights_stay_rounded,
              accentColor: const Color(0xFF2E7D32),
              onTap: () => _openAdhkarStory(_adhkarGroups[1]),
            ),
            const SizedBox(width: 8),
            _buildStoryItemCard(
              title: 'مواقيت الصلاة',
              subtitle: 'أذان وتنبيه',
              avatarIcon: Icons.access_time_filled_rounded,
              accentColor: const Color(0xFF0A3D8F),
              onTap: _openPrayerTimesDialog,
            ),
            const SizedBox(width: 8),
            _buildStoryItemCard(
              title: 'قصص الأنبياء',
              subtitle: 'استماع صوتي',
              avatarIcon: Icons.auto_stories_rounded,
              accentColor: const Color(0xFFE65100),
              onTap: _openProphetStoriesSheet,
            ),
            const SizedBox(width: 8),
            _buildStoryItemCard(
              title: 'إذاعة القرآن',
              subtitle: 'بث مباشر',
              avatarIcon: Icons.radio_rounded,
              accentColor: const Color(0xFFC2185B),
              onTap: _openQuranRadioSheet,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateStoryCard() {
    return Container(
      width: 104,
      height: 180,
      decoration: BoxDecoration(
        color: const Color(0xFFF0F2F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300, width: 0.8),
      ),
      child: Column(
        children: [
          Expanded(
            flex: 62,
            child: Container(
              decoration: BoxDecoration(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(11)),
                image: _cachedUserPhotoProvider != null
                    ? DecorationImage(
                        image: _cachedUserPhotoProvider!,
                        fit: BoxFit.cover,
                      )
                    : null,
                color: const Color(0xFFE7F3FF),
              ),
              child: _cachedUserPhotoProvider == null
                  ? const Center(
                      child: Icon(Icons.person, size: 40, color: fbBlue),
                    )
                  : null,
            ),
          ),
          Expanded(
            flex: 38,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: -18,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: fbBlue,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                      child: const Icon(Icons.add, color: Colors.white, size: 18),
                    ),
                  ),
                ),
                Positioned.fill(
                  top: 14,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Text(
                          'إنشاء قصة',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: fbTextDark,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: 1),
                        Text(
                          'أذكار وورد',
                          style: TextStyle(fontSize: 9.5, color: fbTextGrey),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoryItemCard({
    required String title,
    required String subtitle,
    required IconData avatarIcon,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 104,
        height: 180,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accentColor.withValues(alpha: 0.85),
              accentColor.withValues(alpha: 0.95),
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Icon(avatarIcon, color: Colors.white, size: 16),
              ),
            ),
            Positioned(
              bottom: 8,
              left: 6,
              right: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFacebookWhatIsOnYourMindRow() {
    final currentDhikr =
        _rotatingMindAdhkar[_mindDhikrIndex % _rotatingMindAdhkar.length];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.image_rounded,
            color: Color(0xFF45BD62),
            size: 24,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: _openSurahIndexAndSearch,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.grey.shade300, width: 0.8),
                ),
                child: Text(
                  currentDhikr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: fbTextDark,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _openProfileDialog,
            child: CircleAvatar(
              radius: 20,
              backgroundColor: const Color(0xFFE7F3FF),
              backgroundImage: _cachedUserPhotoProvider,
              child: _cachedUserPhotoProvider == null
                  ? const Icon(Icons.person, color: fbBlue, size: 20)
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostReciterMenu(QuranPost post, int postIndex) {
    return IconButton(
      tooltip: 'اختيار القارئ',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: const Icon(Icons.more_horiz, color: fbTextGrey, size: 21),
      onPressed: () => _openReciterCenterDialog(post, postIndex),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final bannerWidth = (screenWidth - 54).clamp(180.0, 720.0);

    final activePost = (_activePostIndex != null &&
            _activePostIndex! >= 0 &&
            _activePostIndex! < _displayPosts.length)
        ? _displayPosts[_activePostIndex!]
        : null;

    final hasActiveAudio = _activePostId != null ||
        _activeStoryTitle != null ||
        _activeRadioTitle != null;

    return Scaffold(
      backgroundColor: const Color(0xFFE4E6EB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 52,
        titleSpacing: 6,
        leadingWidth: 44,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, color: fbTextDark, size: 25),
          onPressed: _openAppAboutSheet,
        ),
        title: const Text(
          'Facequran',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.fade,
          style: TextStyle(
            color: fbBlue,
            fontSize: 21,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.2,
            fontFamily: 'Cairo',
          ),
        ),
        actions: [
          Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: _dhikrAudioEnabled
                  ? const Color(0xFFE7F3FF)
                  : const Color(0xFFF0F2F5),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: _dhikrAudioEnabled
                  ? 'إيقاف التذكير الصوتي (كل 10 دقائق)'
                  : 'تشغيل التذكير الصوتي (كل 10 دقائق)',
              icon: Icon(
                _dhikrAudioEnabled
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_off_outlined,
                color: _dhikrAudioEnabled ? fbBlue : fbTextDark,
                size: 20,
              ),
              onPressed: () => unawaited(_toggleDhikrAudioReminder()),
            ),
          ),
          Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: const BoxDecoration(
              color: Color(0xFFF0F2F5),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.add, color: fbTextDark, size: 21),
              onPressed: _openAdhkarPickerSheet,
            ),
          ),
          Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.only(left: 10, right: 3),
            decoration: const BoxDecoration(
              color: Color(0xFFF0F2F5),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.search, color: fbTextDark, size: 20),
              onPressed: _openSurahIndexAndSearch,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildTopNavTabs(),
          const Divider(height: 1, color: fbDivider, thickness: 0.5),
          if (_showReminderBanner)
            Container(
              color: const Color(0xFFE7F3FF),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.close, size: 18, color: fbTextGrey),
                    onPressed: () =>
                        setState(() => _showReminderBanner = false),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _scrollToNextUnreadPost,
                    child: const Text(
                      'اقرأ الآن',
                      style: TextStyle(
                        color: fbBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'تذكير اليوم: اقرأ صفحة من مصحف المدينة للحفاظ على وردك.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: Color(0xFF0A3D8F),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.menu_book_rounded, color: fbBlue, size: 18),
                ],
              ),
            ),
          if (_showSearchBar)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: TextField(
                controller: _wordSearchCtrl,
                readOnly: true,
                onTap: _openSurahIndexAndSearch,
                decoration: InputDecoration(
                  hintText: 'ابحث باسم السورة أو افتح الفهرس...',
                  prefixIcon: const Icon(Icons.search, color: fbBlue),
                  filled: true,
                  fillColor: fbBg,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          if (hasActiveAudio)
            Container(
              color: const Color(0xFFE7F3FF),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  if (_isAudioLoading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      _activeRadioTitle != null
                          ? Icons.radio_rounded
                          : Icons.volume_up,
                      color: fbBlue,
                      size: 18,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _activeRadioTitle ??
                          _activeStoryTitle ??
                          (activePost != null
                              ? '${_formatSurahTitleOnce(activePost.surahName)} • ص ${activePost.pageNumber} • آية $_activeAyahNumber'
                              : 'جاري التشغيل...'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (_activePostId != null) ...[
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 30, minHeight: 30),
                      tooltip: _autoFollowPages ? 'إيقاف التتبع' : 'تفعيل التتبع',
                      onPressed: () {
                        setState(() => _autoFollowPages = !_autoFollowPages);
                        if (_autoFollowPages && _activePostIndex != null) {
                          _scrollToPostIndex(_activePostIndex!);
                        }
                      },
                      icon: Icon(
                        _autoFollowPages
                            ? Icons.sync_rounded
                            : Icons.sync_disabled_rounded,
                        color: _autoFollowPages ? fbBlue : fbTextGrey,
                        size: 18,
                      ),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 30, minHeight: 30),
                      onPressed: _playPreviousPost,
                      icon: const Icon(Icons.skip_previous, size: 18),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 30, minHeight: 30),
                      onPressed: _playNextPost,
                      icon: const Icon(Icons.skip_next, size: 18),
                    ),
                  ],
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () => unawaited(_stopAudio()),
                    child: const Text('توقف'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _feedScrollController,
              cacheExtent: 650,
              addAutomaticKeepAlives: false,
              itemCount: _displayPosts.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _buildFacebookWhatIsOnYourMindRow();
                }

                if (index == 1) {
                  return Container(
                    margin: const EdgeInsets.only(top: 8, bottom: 8),
                    child: _buildStoriesTray(),
                  );
                }

                final postIndex = index - 2;
                final post = _displayPosts[postIndex];
                final isPlaying = _activePostId == post.id;
                final isRead = _readPostIds.contains(post.id);

                void toggleRead() {
                  setState(() {
                    if (isRead) {
                      _readPostIds.remove(post.id);
                    } else {
                      _readPostIds.add(post.id);
                    }
                    _recomputeReadSurahsCount();
                  });
                }

                return RepaintBoundary(
                  key: _keyForPost(post.id),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                          child: Row(
                            children: [
                              const _AppBrandLogoAvatar(radius: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            _formatSurahTitleOnce(post.surahName),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                              color: fbTextDark,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Text(
                                          '• Facequran',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: fbBlue,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'الصفحة ${post.pageNumber} • الجزء ${post.juzNumber} • ${_selectedReciter.nameAr}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: fbTextGrey,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.public,
                                          size: 11.5,
                                          color: fbTextGrey,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              _buildPostReciterMenu(post, postIndex),
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 30,
                                  minHeight: 30,
                                ),
                                icon: const Icon(
                                  Icons.close,
                                  color: fbTextGrey,
                                  size: 19,
                                ),
                                onPressed: () {
                                  if (isPlaying) {
                                    unawaited(_stopAudio());
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Text(
                            'صفحة من كتاب الله تعالى • ${_localizeRevelationType(post.revelationType)} • الآيات (${post.fromAyah} - ${post.toAyah}) • تلاوة وتدبر.',
                            style: const TextStyle(
                              fontSize: 13,
                              color: fbTextDark,
                              height: 1.45,
                            ),
                          ),
                        ),
                        _buildMushafPageBody(
                          post,
                          isPlaying,
                          isRead,
                          bannerWidth,
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: toggleRead,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        isRead
                                            ? Icons.thumb_up_alt_rounded
                                            : Icons.thumb_up_off_alt_rounded,
                                        size: 19,
                                        color: isRead
                                            ? fbBlue
                                            : const Color(0xFF65676B),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'قرئت',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isRead
                                              ? fbBlue
                                              : const Color(0xFF65676B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: 0.8,
                              height: 18,
                              color: Colors.grey.shade300,
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => _showTafsir(post),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: const [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 19,
                                        color: Color(0xFF65676B),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'تفسير',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF65676B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: 0.8,
                              height: 18,
                              color: Colors.grey.shade300,
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => isPlaying
                                    ? unawaited(_stopAudio())
                                    : unawaited(_jumpToPostIndex(postIndex)),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        isPlaying
                                            ? Icons.stop_circle_outlined
                                            : Icons.headphones_outlined,
                                        size: 19,
                                        color: isPlaying
                                            ? fbBlue
                                            : const Color(0xFF65676B),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'استماع',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isPlaying
                                              ? fbBlue
                                              : const Color(0xFF65676B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF050505),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuranIndexSheet extends StatefulWidget {
  final List<MapEntry<int, String>> surahIndex;
  final List<QuranPost> allPosts;
  final Set<String> readPostIds;
  final int? selectedSurahNumber;
  final ValueChanged<int?> onSelect;
  final ValueChanged<int> onOpenPage;

  const _QuranIndexSheet({
    required this.surahIndex,
    required this.allPosts,
    required this.readPostIds,
    required this.selectedSurahNumber,
    required this.onSelect,
    required this.onOpenPage,
  });

  @override
  State<_QuranIndexSheet> createState() => _QuranIndexSheetState();
}

class _QuranIndexSheetState extends State<_QuranIndexSheet> {
  static const fbBlue = Color(0xFF1877F2);
  static const fbBg = Color(0xFFF0F2F5);
  static const fbDivider = Color(0xFFCED0D4);
  static const readCardBorder = Color(0xFF1877F2);

  late final TextEditingController _searchCtrl;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _focusNode.unfocus();
    _focusNode.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  ({int pageNumber, bool hasReadProgress}) _resolveTargetPage(
    int surahNumber,
    String surahName,
    int firstPageNumber,
  ) {
    final surahPosts = widget.allPosts
        .where(
          (p) =>
              p.surahNumber == surahNumber ||
              p.surahsOnPage.any((s) => s.trim() == surahName.trim()),
        )
        .toList()
      ..sort((a, b) => a.pageNumber.compareTo(b.pageNumber));

    final readInSurah =
        surahPosts.where((p) => widget.readPostIds.contains(p.id)).toList();

    if (readInSurah.isEmpty) {
      return (pageNumber: firstPageNumber, hasReadProgress: false);
    }

    final lastReadPage = readInSurah.last.pageNumber;
    final nextPage = lastReadPage + 1;
    final hasNextInQuran =
        widget.allPosts.any((p) => p.pageNumber == nextPage);

    return (
      pageNumber: hasNextInQuran ? nextPage : lastReadPage,
      hasReadProgress: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final raw = _searchCtrl.text.trim();
    final norm = _normalizeArabic(raw);
    final numQ = toEnglishNumbers(raw);

    final items = widget.surahIndex.where((entry) {
      if (raw.isEmpty) return true;
      return _normalizeArabic(entry.value).contains(norm) ||
          entry.key.toString() == numQ;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: TextField(
            controller: _searchCtrl,
            focusNode: _focusNode,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'ابحث باسم السورة أو رقمها...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: fbBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const Divider(height: 1, color: fbDivider),
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: fbDivider),
            itemBuilder: (_, i) {
              final entry = items[i];
              final firstPost = widget.allPosts.firstWhere(
                (p) => p.surahNumber == entry.key,
                orElse: () => widget.allPosts.first,
              );
              final selected = widget.selectedSurahNumber == entry.key;
              final target = _resolveTargetPage(
                entry.key,
                entry.value,
                firstPost.pageNumber,
              );

              return ListTile(
                selected: selected,
                selectedTileColor: const Color(0xFFE7F3FF),
                leading: CircleAvatar(
                  backgroundColor:
                      selected ? fbBlue : const Color(0xFFE7F3FF),
                  child: Text(
                    '${entry.key}',
                    style: TextStyle(
                      color: selected ? Colors.white : readCardBorder,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        _formatSurahTitleOnce(entry.value),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (target.hasReadProgress) ...[
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          _focusNode.unfocus();
                          widget.onOpenPage(target.pageNumber);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE7F3FF),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: fbBlue.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.arrow_back_rounded,
                                size: 14,
                                color: fbBlue,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'ص ${target.pageNumber}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: fbBlue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  '${_localizeRevelationType(firstPost.revelationType)} • تبدأ من صفحة ${firstPost.pageNumber} • الجزء ${firstPost.juzNumber}',
                ),
                trailing: IconButton(
                  tooltip: 'الانتقال إلى صفحة ${target.pageNumber}',
                  icon: const Icon(
                    Icons.north_west_rounded,
                    color: fbBlue,
                  ),
                  onPressed: () {
                    _focusNode.unfocus();
                    if (target.hasReadProgress) {
                      widget.onOpenPage(target.pageNumber);
                    } else {
                      widget.onSelect(entry.key);
                    }
                  },
                ),
                onTap: () {
                  _focusNode.unfocus();
                  if (target.hasReadProgress) {
                    widget.onOpenPage(target.pageNumber);
                  } else {
                    widget.onSelect(entry.key);
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
