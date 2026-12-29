import 'dart:async';
import 'dart:convert';
import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'adhan_voices.dart';
import 'adhkar_data.dart';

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
        androidStopForegroundOnPause: false,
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
        album: 'فيس قرءان',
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
        systemActions: const {},
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    mediaItem.add(null);

    final cb = onStopCallback;
    onStopCallback = null;
    cb?.call();

    try {
      await _player.stop();
    } catch (_) {}

    await super.stop();
  }
}

class FaceQuranApp extends StatelessWidget {
  const FaceQuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: faceQuranNavigatorKey,
      title: 'فيس قرءان',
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
  static const String _minshawiBasmalaUrl =
      'https://everyayah.com/data/Minshawy_Murattal_128kbps/001001.mp3';

  final AudioPlayer _splashPlayer = AudioPlayer();
  StreamSubscription<void>? _completeSub;
  Timer? _fallbackTimer;
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();

    _completeSub = _splashPlayer.onPlayerComplete.listen((_) {
      _navigateToFeed();
    });

    _fallbackTimer = Timer(const Duration(seconds: 12), _navigateToFeed);

    unawaited(_playSplashBasmala());
  }

  Future<void> _playSplashBasmala() async {
    try {
      await _splashPlayer.setReleaseMode(ReleaseMode.stop);
      await _splashPlayer.play(UrlSource(_minshawiBasmalaUrl));
    } catch (_) {
      _fallbackTimer?.cancel();
      _fallbackTimer = Timer(const Duration(seconds: 2), _navigateToFeed);
    }
  }

  void _navigateToFeed() {
    if (!mounted || _isNavigating) return;
    _isNavigating = true;
    _fallbackTimer?.cancel();
    unawaited(_completeSub?.cancel());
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

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    unawaited(_completeSub?.cancel());
    unawaited(_splashPlayer.stop().catchError((_) {}));
    unawaited(_splashPlayer.dispose().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fbBlue,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'فيس قرءان',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 18),
              const _ThreeDotsLoader(),
              const SizedBox(height: 28),
              TextButton(
                onPressed: _navigateToFeed,
                child: const Text(
                  'تخطي',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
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
      builder: (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final phase = (_ctrl.value - i * 0.22) % 1.0;
          final norm = phase < 0 ? phase + 1.0 : phase;
          final factor = (1.0 - (norm - 0.5).abs() * 2.0).clamp(0.0, 1.0);
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 5),
            child: Opacity(
              opacity: 0.35 + 0.65 * factor,
              child: Transform.scale(
                scale: 0.65 + 0.45 * factor,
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
      ),
    );
  }
}

class _AppBrandLogoAvatar extends StatelessWidget {
  final double radius;
  const _AppBrandLogoAvatar({this.radius = 19});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        color: const Color(0xFF1877F2),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFE7F3FF), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'lib/assets/app_logo.png',
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Icon(
          Icons.menu_book_rounded,
          color: Colors.white,
          size: 20,
        ),
      ),
    );
  }
}

class IbtihalTrack {
  final String id;
  final String title;
  final String reciter;
  final List<String> archiveIdentifiers;
  final int trackIndex;
  final String searchQuery;
  final String directUrl;

  const IbtihalTrack({
    required this.id,
    required this.title,
    this.reciter = 'الشيخ سيد النقشبندي',
    required this.archiveIdentifiers,
    this.trackIndex = 0,
    required this.searchQuery,
    this.directUrl = '',
  });
}

const List<IbtihalTrack> naqshbandiIbtihalat = [
  IbtihalTrack(
    id: 'mawlaya',
    title: 'مولاي إني ببابك',
    archiveIdentifiers: ['Naqshbandi_Mawlaya', 'Sayed_Naqshbandi'],
    searchQuery: 'Naqshbandi Mawlaya',
  ),
  IbtihalTrack(
    id: 'nafsi_tashku',
    title: 'نفسي تشكو',
    archiveIdentifiers: ['Sayed_Naqshbandi', 'naqshbandi-ibtihalat'],
    trackIndex: 1,
    searchQuery: 'Naqshbandi nafsi',
  ),
  IbtihalTrack(
    id: 'ya_rabbi',
    title: 'يا رب إن عظمت ذنوبي',
    archiveIdentifiers: ['Sayed_Naqshbandi', 'naqshbandi-ibtihalat'],
    trackIndex: 2,
    searchQuery: 'Naqshbandi ya rabbi',
  ),
  IbtihalTrack(
    id: 'ayyuha_al_mukhtar',
    title: 'أيها المختار فينا',
    archiveIdentifiers: ['Sayed_Naqshbandi', 'naqshbandi-ibtihalat'],
    trackIndex: 3,
    searchQuery: 'Naqshbandi mukhtar',
  ),
];

const String _muawwidhatText =
    '﴿قُلْ هُوَ اللَّهُ أَحَدٌ (1) اللَّهُ الصَّمَدُ (2) لَمْ يَلِدْ وَلَمْ يُولَدْ (3) وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ (4)﴾ [سورة الإخلاص]\n'
    '(ثلاث مرّات). رواه الترمذي.\n\n'
    '﴿قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ (1) مِن شَرِّ مَا خَلَقَ (2) وَمِن شَرِّ غَاسِقٍ إِذَا وَقَبَ (3) وَمِن شَرِّ النَّفَّاثَاتِ فِي الْعُقَدِ (4) وَمِن شَرِّ حَاسِدٍ إِذَا حَسَدَ (5)﴾ [سورة الفلق]\n'
    '(ثلاث مرّات). رواه الترمذي.\n\n'
    '﴿قُلْ أَعُوذُ بِرَبِّ النَّاسِ (1) مَلِكِ النَّاسِ (2) إِلَٰهِ النَّاسِ (3) مِن شَرِّ الْوَسْوَاسِ الْخَنَّاسِ (4) الَّذِي يُوَسْوِسُ فِي صُدُورِ النَّاسِ (5) مِنَ الْجِنَّةِ وَالنَّاسِ (6)﴾ [سورة الناس]\n'
    '(ثلاث مرّات). رواه الترمذي.';

// ==================== أذكار الصباح والمساء المخصصة ====================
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
        'اللهم إني أمسيت أُشهدك، وأُشهد حملة عرشك وملائكتك وجميع خلقك، أنك أنت الله، وحدك لا شريك لك، وأن محمداً عبدك ورسولك. (أربع مرات). رواه أبو داود والترمذي.',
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

enum AdhkarArtKind { morningSun, eveningMoon }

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
        kind == AdhkarArtKind.morningSun
            ? Icons.wb_sunny_rounded
            : Icons.nights_stay_rounded,
        color: accentColor,
        size: size * 0.52,
      ),
    );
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
  const QuranReciter({
    required this.id,
    required this.nameAr,
    required this.everyAyahFolder,
  });
}

const List<QuranReciter> quranReciters = [
  QuranReciter(
    id: 'alafasy',
    nameAr: 'مشاري راشد العفاسي',
    everyAyahFolder: 'Alafasy_128kbps',
  ),
  QuranReciter(
    id: 'minshawi_murattal',
    nameAr: 'محمد صديق المنشاوي (مرتل)',
    everyAyahFolder: 'Minshawy_Murattal_128kbps',
  ),
  QuranReciter(
    id: 'husary',
    nameAr: 'محمود خليل الحصري',
    everyAyahFolder: 'Husary_128kbps',
  ),
];

class QuranAudioController {
  final AudioPlayer player = AudioPlayer();

  String _pad3(int n) => n.toString().padLeft(3, '0');

  String ayahUrl({
    required QuranReciter reciter,
    required int surahNumber,
    required int ayahNumber,
  }) {
    final code = '${_pad3(surahNumber)}${_pad3(ayahNumber)}';
    return 'https://everyayah.com/data/${reciter.everyAyahFolder}/$code.mp3';
  }

  Future<void> playMedia({
    required String url,
    required String title,
    required String artist,
  }) async {
    if (quranAudioHandler != null) {
      await quranAudioHandler!.playAyahUrl(url: url, title: title, artist: artist);
      return;
    }
    await player.setReleaseMode(ReleaseMode.stop);
    await player.stop();
    await player.play(UrlSource(url));
  }

  Future<void> playAdhanVoice(AdhanVoice voice) async {
    if (!voice.isAsset) {
      await playMedia(
        url: voice.assetOrUrl,
        title: 'الأذان • ${voice.nameAr}',
        artist: voice.nameAr,
      );
      return;
    }

    final assetPath = voice.assetOrUrl.startsWith('assets/')
        ? voice.assetOrUrl.substring('assets/'.length)
        : voice.assetOrUrl;

    if (quranAudioHandler != null) {
      await quranAudioHandler!.stop();
    }
    await player.setReleaseMode(ReleaseMode.stop);
    await player.stop();
    await player.play(AssetSource(assetPath));
  }

  Future<void> stopFast() async {
    if (quranAudioHandler != null) {
      unawaited(quranAudioHandler!.stop());
    }
    unawaited(player.stop().catchError((_) {}));
  }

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

class QuranFeedPage extends StatefulWidget {
  const QuranFeedPage({super.key});
  @override
  State<QuranFeedPage> createState() => _QuranFeedPageState();
}

class _QuranFeedPageState extends State<QuranFeedPage>
    with WidgetsBindingObserver {
  static const fbBlue = Color(0xFF1877F2);
  static const fbSoftBlue = Color(0xFFE7F3FF);
  static const fbBg = Color(0xFFF0F2F5);
  static const fbTextDark = Color(0xFF050505);
  static const fbTextGrey = Color(0xFF65676B);
  static const fbDivider = Color(0xFFCED0D4);
  static const readCardBorder = Color(0xFF2E7D32);
  static const readCardText = Color(0xFF1B5E20);

  static const String _sadaqallahOnCloseKey = 'sadaqallah_on_close_v1';
  static const String _minshawiSadaqallahUrl =
      'https://everyayah.com/data/Minshawy_Murattal_128kbps/001001.mp3';

  final ScrollController _feedScrollController = ScrollController();
  final QuranAudioController _audio = QuranAudioController();
  final Map<String, GlobalKey> _postCardKeys = {};

  List<QuranPost> _displayPosts = [];
  final Map<String, int> _adhkarRemaining = {};
  final Set<String> _readPostIds = {};
  final Map<String, List<String>> _archiveMp3Cache = {};

  AdhanVoice _selectedAdhanVoice = adhanVoiceById(defaultAdhanVoiceId);
  bool _playSadaqallahOnClose = true;
  bool _isPlayingOutro = false;
  DateTime? _lastOutroPlayedAt;

  QuranReciter _selectedReciter = quranReciters.first;

  String? _activePostId;
  int? _activePostIndex;
  int _queueIndexInPost = 0;
  String? _activeStoryTitle;
  String? _activeRadioTitle;
  int? _activeIbtihalIndex;
  bool _autoPlayIbtihalat = false;
  bool _isAdvancingQueue = false;
  bool _isAudioLoading = false;

  bool get _hasActiveAudio =>
      _activePostId != null ||
      _activeStoryTitle != null ||
      _activeRadioTitle != null ||
      _isAudioLoading;

  late final List<AdhkarGroupSpec> _adhkarGroups = [
    const AdhkarGroupSpec(
      prefix: 'morning',
      title: 'أذكار الصباح',
      subtitle: 'حصن اليوم',
      items: customMorningAdhkar,
      accentColor: fbBlue,
      artKind: AdhkarArtKind.morningSun,
    ),
    const AdhkarGroupSpec(
      prefix: 'evening',
      title: 'أذكار المساء',
      subtitle: 'سكينة الليل',
      items: customEveningAdhkar,
      accentColor: Color(0xFF1B5E20),
      artKind: AdhkarArtKind.eveningMoon,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bindAudioCallbacks();

    _audio.player.onPlayerComplete.listen((_) async {
      if (quranAudioHandler == null) {
        if (_activeIbtihalIndex != null && _autoPlayIbtihalat) {
          await _playNextIbtihal();
        } else {
          await _playNextInPostQueue();
        }
      }
    });

    _initAdhkarCounters();
    unawaited(_loadSavedAdhkarCounters());
    unawaited(_loadSadaqallahOnClosePref());
    unawaited(_loadSelectedAdhanVoice());
    unawaited(_loadQuran());
  }

  void _bindAudioCallbacks() {
    quranAudioHandler?.onSkipNextCallback = () {
      if (_activeIbtihalIndex != null) {
        unawaited(_playNextIbtihal());
      } else {
        unawaited(_playNextPost());
      }
    };
    quranAudioHandler?.onSkipPreviousCallback = () {
      if (_activeIbtihalIndex != null) {
        unawaited(_playPreviousIbtihal());
      } else {
        unawaited(_playPreviousPost());
      }
    };
    quranAudioHandler?.onStopCallback = () => unawaited(_stopAudio());
    quranAudioHandler?.onTrackCompletedCallback = () {
      if (_activeIbtihalIndex != null && _autoPlayIbtihalat) {
        unawaited(_playNextIbtihal());
      } else {
        unawaited(_playNextInPostQueue());
      }
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_playMinshawiSadaqallahIfIdle());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _feedScrollController.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _loadSelectedAdhanVoice() async {
    final voice = await loadSavedAdhanVoice();
    if (!mounted) return;
    setState(() => _selectedAdhanVoice = voice);
  }

  Future<void> _selectAdhanVoice(AdhanVoice voice) async {
    setState(() => _selectedAdhanVoice = voice);
    await saveSelectedAdhanVoiceId(voice.id);
  }

  Future<void> _previewOrPlayAdhan({AdhanVoice? voice}) async {
    final target = voice ?? _selectedAdhanVoice;
    _isAdvancingQueue = false;
    _activeIbtihalIndex = null;
    _bindAudioCallbacks();
    setState(() {
      _activePostId = null;
      _activePostIndex = null;
      _activeRadioTitle = null;
      _activeStoryTitle = 'الأذان: ${target.nameAr}';
      _isAudioLoading = true;
    });
    try {
      await _audio.playAdhanVoice(target);
      if (!mounted) return;
      setState(() => _isAudioLoading = false);
    } catch (_) {
      await _stopAudio();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تشغيل ${target.nameAr}')),
      );
    }
  }

  Future<void> _loadSadaqallahOnClosePref() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _playSadaqallahOnClose = prefs.getBool(_sadaqallahOnCloseKey) ?? true;
    });
  }

  Future<void> _setSadaqallahOnClosePref(bool value) async {
    setState(() => _playSadaqallahOnClose = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sadaqallahOnCloseKey, value);
  }

  Future<void> _playMinshawiSadaqallahIfIdle() async {
    if (!_playSadaqallahOnClose || _hasActiveAudio || _isPlayingOutro) return;
    final now = DateTime.now();
    if (_lastOutroPlayedAt != null &&
        now.difference(_lastOutroPlayedAt!) < const Duration(minutes: 2)) {
      return;
    }
    _isPlayingOutro = true;
    _lastOutroPlayedAt = now;
    try {
      await _audio.playMedia(
        url: _minshawiSadaqallahUrl,
        title: 'صدق الله العظيم',
        artist: 'محمد صديق المنشاوي',
      );
    } catch (_) {
    } finally {
      _isPlayingOutro = false;
    }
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

  Future<List<String>> _resolveArchiveMp3s(String identifier) async {
    final cached = _archiveMp3Cache[identifier];
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final res = await http
          .get(Uri.parse('https://archive.org/metadata/$identifier/files'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        final list =
            (decoded is Map ? decoded['result'] : decoded) as List? ?? const [];
        final urls = list
            .map((item) => (item['name'] ?? '').toString())
            .where((name) => name.toLowerCase().endsWith('.mp3'))
            .map(
              (name) =>
                  'https://archive.org/download/$identifier/${Uri.encodeComponent(name)}',
            )
            .toList()
          ..sort();
        if (urls.isNotEmpty) {
          _archiveMp3Cache[identifier] = urls;
          return urls;
        }
      }
    } catch (_) {}
    return const [];
  }

  Future<List<String>> _searchArchiveIbtihalatUrls(String query) async {
    final cacheKey = 'search:$query';
    final cached = _archiveMp3Cache[cacheKey];
    if (cached != null && cached.isNotEmpty) return cached;
    final foundUrls = <String>[];
    try {
      final uri = Uri.parse(
        'https://archive.org/advancedsearch.php'
        '?q=${Uri.encodeComponent('($query) AND mediatype:audio')}'
        '&fl[]=identifier&rows=5&output=json',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        final docs =
            (decoded['response']?['docs'] as List? ?? const []).cast();
        for (final doc in docs) {
          final id = (doc['identifier'] ?? '').toString().trim();
          if (id.isEmpty) continue;
          final urls = await _resolveArchiveMp3s(id);
          for (final u in urls) {
            if (!foundUrls.contains(u)) foundUrls.add(u);
            if (foundUrls.length >= 10) break;
          }
          if (foundUrls.length >= 10) break;
        }
      }
    } catch (_) {}
    if (foundUrls.isNotEmpty) _archiveMp3Cache[cacheKey] = foundUrls;
    return foundUrls;
  }

  Future<void> _playIbtihalAtIndex(int index) async {
    if (index < 0 || index >= naqshbandiIbtihalat.length) return;
    final track = naqshbandiIbtihalat[index];
    _isAdvancingQueue = false;
    _activeIbtihalIndex = index;
    _bindAudioCallbacks();
    setState(() {
      _activePostId = null;
      _activePostIndex = null;
      _activeRadioTitle = null;
      _activeStoryTitle = 'ابتهال: ${track.title}';
      _isAudioLoading = true;
    });

    final candidates = <String>[
      if (track.directUrl.isNotEmpty) track.directUrl,
    ];
    for (final id in track.archiveIdentifiers) {
      final urls = await _resolveArchiveMp3s(id);
      if (urls.isNotEmpty) {
        final safeIdx = track.trackIndex.clamp(0, urls.length - 1);
        candidates.add(urls[safeIdx]);
        for (final u in urls) {
          if (!candidates.contains(u)) candidates.add(u);
        }
      }
    }
    if (candidates.isEmpty) {
      candidates.addAll(await _searchArchiveIbtihalatUrls(track.searchQuery));
    }

    for (final url in candidates) {
      if (!mounted || _activeIbtihalIndex != index) return;
      try {
        await _audio
            .playMedia(url: url, title: track.title, artist: track.reciter)
            .timeout(const Duration(seconds: 12));
        if (!mounted || _activeIbtihalIndex != index) return;
        setState(() => _isAudioLoading = false);
        return;
      } catch (_) {}
    }

    unawaited(_stopAudio());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تعذر تشغيل ابتهال "${track.title}" حالياً.')),
    );
  }

  Future<void> _playNextIbtihal() async {
    final current = _activeIbtihalIndex;
    if (current == null) return;
    await _playIbtihalAtIndex((current + 1) % naqshbandiIbtihalat.length);
  }

  Future<void> _playPreviousIbtihal() async {
    final current = _activeIbtihalIndex;
    if (current == null) return;
    await _playIbtihalAtIndex(
      (current - 1 + naqshbandiIbtihalat.length) % naqshbandiIbtihalat.length,
    );
  }

  Future<T?> _showFacebookCenterDialog<T>({
    required String title,
    required IconData icon,
    required WidgetBuilder bodyBuilder,
    String? subtitle,
    List<Widget>? headerActions,
    double maxWidth = 560,
    double maxHeightFactor = 0.88,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: title,
      barrierColor: const Color(0xFF050505).withValues(alpha: 0.56),
      transitionDuration: const Duration(milliseconds: 360),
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
                      horizontal: 12,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: fbBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.7),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: fbBlue.withValues(alpha: 0.22),
                          blurRadius: 28,
                          spreadRadius: 2,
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
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                              colors: [Color(0xFF0A3D8F), fbBlue],
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(icon, color: Colors.white, size: 20),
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
                                        fontSize: 16,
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
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                ),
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
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final curvedIn = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        final fadeCurve = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        );
        final slideAnim = Tween<Offset>(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).animate(curvedIn);

        return FadeTransition(
          opacity: fadeCurve,
          child: SlideTransition(
            position: slideAnim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.90, end: 1.0).animate(curvedIn),
              child: child,
            ),
          ),
        );
      },
    );
  }

  void _openAdhanPickerSheet() {
    _showFacebookCenterDialog<void>(
      title: 'اختيار صوت الأذان',
      subtitle: 'الافتراضي: الشيخ سيد النقشبندي',
      icon: Icons.notifications_active_rounded,
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: adhanVoices.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final voice = adhanVoices[i];
            final selected = _selectedAdhanVoice.id == voice.id;
            return Card(
              elevation: 0,
              color: selected ? fbSoftBlue : Colors.white,
              child: ListTile(
                leading: Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: fbBlue,
                ),
                title: Text(
                  voice.nameAr,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  voice.isAsset ? 'ملف محلي داخل التطبيق' : 'بث صوتي',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.play_circle_fill, color: fbBlue),
                  onPressed: () => unawaited(_previewOrPlayAdhan(voice: voice)),
                ),
                onTap: () async {
                  await _selectAdhanVoice(voice);
                  setModalState(() {});
                },
              ),
            );
          },
        ),
      ),
    );
  }

  void _openAdhkarPickerSheet() {
    _showFacebookCenterDialog<void>(
      title: 'الأذكار اليومية',
      subtitle: 'الصباح والمساء',
      icon: Icons.auto_stories_rounded,
      bodyBuilder: (ctx) => ListView.separated(
        padding: const EdgeInsets.all(14),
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
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFD8DADF)),
              ),
              child: Row(
                children: [
                  AdhkarIllustrationBadge(
                    kind: group.artKind,
                    accentColor: group.accentColor,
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
                          ),
                        ),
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
                  Chip(
                    label: Text('$completed/${group.items.length}'),
                    backgroundColor: group.accentColor.withValues(alpha: 0.12),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openAdhkarStory(AdhkarGroupSpec group) {
    final items = group.items;

    _showFacebookCenterDialog<void>(
      title: group.title,
      subtitle: group.subtitle,
      icon: Icons.auto_stories_rounded,
      headerActions: [
        IconButton(
          tooltip: 'إعادة ضبط جميع الأذكار',
          onPressed: () {
            setState(() {
              for (int i = 0; i < items.length; i++) {
                _adhkarRemaining['${group.prefix}_$i'] = items[i].targetCount;
              }
            });
            unawaited(_persistAdhkarCounters());
          },
          icon: const Icon(Icons.refresh, color: Colors.white),
        ),
      ],
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final completedCount = List.generate(items.length, (i) {
            final rem =
                _adhkarRemaining['${group.prefix}_$i'] ?? items[i].targetCount;
            return rem == 0 ? 1 : 0;
          }).fold(0, (a, b) => a + b);

          return Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    AdhkarIllustrationBadge(
                      kind: group.artKind,
                      accentColor: group.accentColor,
                      size: 38,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'تم إتمام $completedCount من ${items.length} ذكر',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: group.accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: fbDivider),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final item = items[i];
                    final key = '${group.prefix}_$i';
                    final rem = _adhkarRemaining[key] ?? item.targetCount;

                    return _FacebookDhikrCard(
                      index: i,
                      item: item,
                      remaining: rem,
                      accentColor: group.accentColor,
                      onDecrement: () {
                        if (rem <= 0) return;
                        setState(() => _adhkarRemaining[key] = rem - 1);
                        unawaited(_persistAdhkarCounters());
                        setModalState(() {});
                      },
                      onResetItem: () {
                        setState(
                          () => _adhkarRemaining[key] = item.targetCount,
                        );
                        unawaited(_persistAdhkarCounters());
                        setModalState(() {});
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openNaqshbandiStoryViewer() {
    final initialIndex = _activeIbtihalIndex ?? 0;
    final pageController = PageController(initialPage: initialIndex);

    if (_activeIbtihalIndex == null) {
      unawaited(_playIbtihalAtIndex(initialIndex));
    }

    _showFacebookCenterDialog<void>(
      title: 'قصة ابتهالات النقشبندي',
      subtitle: 'الشيخ سيد النقشبندي',
      icon: Icons.music_note_rounded,
      headerActions: [
        IconButton(
          tooltip: 'إيقاف التشغيل',
          onPressed: () => unawaited(_stopAudio()),
          icon: const Icon(Icons.stop_circle_outlined, color: Colors.white),
        ),
      ],
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final currentIdx = (_activeIbtihalIndex ?? initialIndex)
              .clamp(0, naqshbandiIbtihalat.length - 1);

          return Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Row(
                  children: List.generate(naqshbandiIbtihalat.length, (i) {
                    final active = i <= currentIdx;
                    return Expanded(
                      child: Container(
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: active ? fbBlue : fbDivider,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: pageController,
                  itemCount: naqshbandiIbtihalat.length,
                  onPageChanged: (index) async {
                    await _playIbtihalAtIndex(index);
                    if (ctx.mounted) setModalState(() {});
                  },
                  itemBuilder: (_, i) {
                    final track = naqshbandiIbtihalat[i];
                    final isCurrent = _activeIbtihalIndex == i;

                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFD8DADF)),
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: 38,
                              backgroundColor: isCurrent ? fbBlue : fbSoftBlue,
                              child: Icon(
                                isCurrent && _isAudioLoading
                                    ? Icons.hourglass_top_rounded
                                    : isCurrent
                                        ? Icons.graphic_eq_rounded
                                        : Icons.music_note_rounded,
                                size: 36,
                                color: isCurrent ? Colors.white : fbBlue,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              track.title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: fbTextDark,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              track.reciter,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: fbTextGrey,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  iconSize: 36,
                                  onPressed: () async {
                                    final prev = (i -
                                            1 +
                                            naqshbandiIbtihalat.length) %
                                        naqshbandiIbtihalat.length;
                                    await pageController.animateToPage(
                                      prev,
                                      duration:
                                          const Duration(milliseconds: 250),
                                      curve: Curves.easeInOut,
                                    );
                                  },
                                  icon: const Icon(Icons.skip_next_rounded),
                                ),
                                const SizedBox(width: 12),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        isCurrent ? Colors.red : fbBlue,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                      vertical: 12,
                                    ),
                                  ),
                                  onPressed: () async {
                                    if (isCurrent) {
                                      await _stopAudio();
                                    } else {
                                      await _playIbtihalAtIndex(i);
                                    }
                                    if (ctx.mounted) setModalState(() {});
                                  },
                                  icon: Icon(
                                    isCurrent
                                        ? Icons.stop_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                  label: Text(isCurrent ? 'إيقاف' : 'تشغيل'),
                                ),
                                const SizedBox(width: 12),
                                IconButton(
                                  iconSize: 36,
                                  onPressed: () async {
                                    final next =
                                        (i + 1) % naqshbandiIbtihalat.length;
                                    await pageController.animateToPage(
                                      next,
                                      duration:
                                          const Duration(milliseconds: 250),
                                      curve: Curves.easeInOut,
                                    );
                                  },
                                  icon: const Icon(Icons.skip_previous_rounded),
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
              Container(
                color: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'تشغيل متتابع للابتهالات',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Switch(
                      value: _autoPlayIbtihalat,
                      activeTrackColor: fbBlue,
                      onChanged: (v) {
                        setState(() => _autoPlayIbtihalat = v);
                        setModalState(() {});
                      },
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openNaqshbandiIbtihalatSheet() {
    String query = '';
    _showFacebookCenterDialog<void>(
      title: 'ابتهالات النقشبندي',
      subtitle: 'الشيخ سيد النقشبندي',
      icon: Icons.music_note_rounded,
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = naqshbandiIbtihalat.where((t) {
            if (query.trim().isEmpty) return true;
            return _normalizeArabic(t.title).contains(_normalizeArabic(query));
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setModalState(() => query = v),
                        decoration: InputDecoration(
                          hintText: 'ابحث عن ابتهال...',
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('متتابع'),
                      selected: _autoPlayIbtihalat,
                      onSelected: (v) {
                        setState(() => _autoPlayIbtihalat = v);
                        setModalState(() {});
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final track = filtered[i];
                    final realIndex = naqshbandiIbtihalat.indexOf(track);
                    final isPlaying = _activeIbtihalIndex == realIndex;
                    return Card(
                      elevation: 0,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isPlaying ? fbBlue : fbSoftBlue,
                          child: Icon(
                            isPlaying
                                ? Icons.volume_up_rounded
                                : Icons.music_note_rounded,
                            color: isPlaying ? Colors.white : fbBlue,
                          ),
                        ),
                        title: Text(
                          track.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(track.reciter),
                        trailing: IconButton(
                          icon: Icon(
                            isPlaying
                                ? Icons.stop_circle
                                : Icons.play_circle_fill,
                            color: isPlaying ? Colors.red : fbBlue,
                          ),
                          onPressed: () async {
                            if (isPlaying) {
                              await _stopAudio();
                            } else {
                              await _playIbtihalAtIndex(realIndex);
                            }
                            setModalState(() {});
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openAppAboutSheet() {
    _showFacebookCenterDialog<void>(
      title: 'عن تطبيق فيس قرءان',
      subtitle: 'إعدادات الصوت والأذان',
      icon: Icons.info_outline_rounded,
      bodyBuilder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: fbDivider),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.notifications_active_rounded,
                  color: fbBlue,
                ),
                title: const Text(
                  'صوت الأذان المختار',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
                subtitle: Text(_selectedAdhanVoice.nameAr),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAdhanPickerSheet();
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: fbDivider),
              ),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: fbBlue,
                title: const Text(
                  'تشغيل "صدق الله العظيم" عند الإغلاق',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'يعمل فقط إذا لم يكن هناك صوت نشط داخل التطبيق',
                  style: TextStyle(fontSize: 11.5, color: fbTextGrey),
                ),
                value: _playSadaqallahOnClose,
                onChanged: (val) async {
                  await _setSadaqallahOnClosePref(val);
                  setSheetState(() {});
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _stopAudio() async {
    _isAdvancingQueue = false;
    _activeIbtihalIndex = null;
    if (mounted) {
      setState(() {
        _activePostId = null;
        _activePostIndex = null;
        _queueIndexInPost = 0;
        _activeStoryTitle = null;
        _activeRadioTitle = null;
        _isAudioLoading = false;
      });
    }
    await _audio.stopFast();
  }

  Future<void> _jumpToPostIndex(int targetIndex) async {
    if (targetIndex < 0 || targetIndex >= _displayPosts.length) return;
    final post = _displayPosts[targetIndex];
    if (post.ayahs.isEmpty) return;
    _isAdvancingQueue = true;
    _activeIbtihalIndex = null;
    _bindAudioCallbacks();
    setState(() {
      _activeStoryTitle = null;
      _activeRadioTitle = null;
      _activePostId = post.id;
      _activePostIndex = targetIndex;
      _queueIndexInPost = 0;
      _isAudioLoading = true;
    });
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

  Future<void> _playCurrentQueuedAyah(QuranPost post) async {
    if (!_isAdvancingQueue || _queueIndexInPost >= post.ayahs.length) return;
    final ayah = post.ayahs[_queueIndexInPost];
    try {
      final url = _audio.ayahUrl(
        reciter: _selectedReciter,
        surahNumber: ayah.surahNumber,
        ayahNumber: ayah.numberInSurah,
      );
      await _audio.playMedia(
        url: url,
        title: '${ayah.surahName} • ص ${post.pageNumber}',
        artist: _selectedReciter.nameAr,
      );
      if (!mounted) return;
      setState(() => _isAudioLoading = false);
    } catch (_) {
      await _stopAudio();
    }
  }

  Future<void> _playNextInPostQueue() async {
    if (!_isAdvancingQueue || _activePostIndex == null) return;
    final post = _displayPosts[_activePostIndex!];
    final nextIdx = _queueIndexInPost + 1;
    if (nextIdx < post.ayahs.length) {
      setState(() {
        _queueIndexInPost = nextIdx;
        _isAudioLoading = true;
      });
      await _playCurrentQueuedAyah(post);
    } else if (_activePostIndex! + 1 < _displayPosts.length) {
      await _jumpToPostIndex(_activePostIndex! + 1);
    } else {
      await _stopAudio();
    }
  }

  Future<void> _loadQuran() async {
    try {
      final rawJson =
          await rootBundle.loadString('lib/assets/quran_uthmani.json');
      final decoded = json.decode(rawJson) as Map<String, dynamic>;
      final rawSurahs =
          (decoded['data']?['surahs'] ?? decoded['surahs']) as List;

      final Map<int, List<QuranAyahItem>> ayahsByPage = {};
      final Map<int, int> juzByPage = {};
      final Map<int, String> revByPage = {};
      final Map<int, List<String>> surahsOnPageMap = {};

      for (final s in rawSurahs) {
        final sMap = s as Map<String, dynamic>;
        final sNum = int.tryParse(sMap['number'].toString()) ?? 1;
        final sName = sMap['name']?.toString() ?? '';
        final rev = sMap['revelationType']?.toString() ?? 'مكية';
        for (final a in (sMap['ayahs'] as List)) {
          final aMap = a as Map<String, dynamic>;
          final page = int.tryParse(aMap['page'].toString()) ?? 1;
          final juz = int.tryParse(aMap['juz'].toString()) ?? 1;
          final numInSurah =
              int.tryParse(aMap['numberInSurah'].toString()) ?? 1;
          ayahsByPage.putIfAbsent(page, () => []).add(
                QuranAyahItem(
                  surahNumber: sNum,
                  surahName: sName,
                  numberInSurah: numInSurah,
                  text: aMap['text']?.toString() ?? '',
                ),
              );
          juzByPage.putIfAbsent(page, () => juz);
          revByPage.putIfAbsent(page, () => rev);
          final list = surahsOnPageMap.putIfAbsent(page, () => []);
          if (!list.contains(sName)) list.add(sName);
        }
      }

      final pages = ayahsByPage.keys.toList()..sort();
      final posts = pages.map((p) {
        final list = ayahsByPage[p]!;
        return QuranPost(
          id: 'page_$p',
          surahNumber: list.first.surahNumber,
          surahName: list.first.surahName,
          surahsOnPage: surahsOnPageMap[p] ?? [list.first.surahName],
          revelationType: revByPage[p] ?? 'مكية',
          juzNumber: juzByPage[p] ?? 1,
          pageNumber: p,
          fromAyah: list.first.numberInSurah,
          toAyah: list.last.numberInSurah,
          ayahs: list,
        );
      }).toList();

      if (!mounted) return;
      setState(() => _displayPosts = posts);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE4E6EB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 54,
        titleSpacing: 6,
        leadingWidth: 44,
        leading: IconButton(
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.menu_rounded, color: fbTextDark, size: 24),
          onPressed: _openAppAboutSheet,
        ),
        title: const Align(
          alignment: AlignmentDirectional.centerStart,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'فيس قرءان',
              maxLines: 1,
              softWrap: false,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                color: fbBlue,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                fontFamily: 'Cairo',
              ),
            ),
          ),
        ),
        actions: [
          IconButton(
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            padding: EdgeInsets.zero,
            tooltip: 'صوت الأذان',
            icon: const Icon(
              Icons.notifications_active_rounded,
              color: fbTextDark,
              size: 20,
            ),
            onPressed: _openAdhanPickerSheet,
          ),
          IconButton(
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            padding: EdgeInsets.zero,
            tooltip: 'ابتهالات النقشبندي',
            icon: const Icon(
              Icons.music_note_rounded,
              color: fbTextDark,
              size: 20,
            ),
            onPressed: _openNaqshbandiIbtihalatSheet,
          ),
          IconButton(
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            padding: EdgeInsets.zero,
            tooltip: 'الأذكار',
            icon: const Icon(
              Icons.auto_stories_rounded,
              color: fbTextDark,
              size: 20,
            ),
            onPressed: _openAdhkarPickerSheet,
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          _StoriesStrip(
            activeIbtihalIndex: _activeIbtihalIndex,
            onOpenNaqshbandiStory: _openNaqshbandiStoryViewer,
            onOpenAdhkarPicker: _openAdhkarPickerSheet,
          ),
          if (_hasActiveAudio)
            Container(
              color: fbSoftBlue,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.volume_up, color: fbBlue, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _activeStoryTitle ?? 'جاري التشغيل...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  TextButton(
                    onPressed: () => unawaited(_stopAudio()),
                    child: const Text('توقف'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _feedScrollController,
              itemCount: _displayPosts.length,
              itemBuilder: (context, index) {
                final post = _displayPosts[index];
                final isPlaying = _activePostId == post.id;
                final isRead = _readPostIds.contains(post.id);

                return Container(
                  key: _postCardKeys.putIfAbsent(post.id, () => GlobalKey()),
                  margin: const EdgeInsets.only(bottom: 8),
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        leading: const _AppBrandLogoAvatar(radius: 19),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                post.surahName.startsWith('سورة')
                                    ? post.surahName
                                    : 'سورة ${post.surahName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              '• فيس قرءان',
                              softWrap: false,
                              style: TextStyle(
                                color: fbBlue,
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          'الصفحة ${post.pageNumber} • الجزء ${post.juzNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: Icon(
                            isPlaying
                                ? Icons.stop_circle
                                : Icons.headphones_outlined,
                            color: isPlaying ? fbBlue : fbTextGrey,
                          ),
                          onPressed: () => isPlaying
                              ? unawaited(_stopAudio())
                              : unawaited(_jumpToPostIndex(index)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                        child: Text(
                          post.ayahs
                              .map(
                                (a) =>
                                    '${a.text} ﴿${toArabicIndicNumbers(a.numberInSurah)}﴾',
                              )
                              .join(' '),
                          textAlign: TextAlign.justify,
                          style: const TextStyle(fontSize: 21, height: 2.0),
                        ),
                      ),
                      const Divider(height: 1),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () => setState(() {
                                if (isRead) {
                                  _readPostIds.remove(post.id);
                                } else {
                                  _readPostIds.add(post.id);
                                }
                              }),
                              icon: Icon(
                                isRead
                                    ? Icons.check_circle
                                    : Icons.thumb_up_off_alt,
                                color: isRead ? readCardBorder : fbTextGrey,
                              ),
                              label: Text(
                                'قرئت',
                                style: TextStyle(
                                  color: isRead ? readCardText : fbTextGrey,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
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
  }
}

class _StoriesStrip extends StatelessWidget {
  final int? activeIbtihalIndex;
  final VoidCallback onOpenNaqshbandiStory;
  final VoidCallback onOpenAdhkarPicker;

  const _StoriesStrip({
    required this.activeIbtihalIndex,
    required this.onOpenNaqshbandiStory,
    required this.onOpenAdhkarPicker,
  });

  @override
  Widget build(BuildContext context) {
    const fbBlue = Color(0xFF1877F2);
    final isPlaying = activeIbtihalIndex != null;

    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SizedBox(
        height: 156,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          children: [
            _StoryCard(
              title: 'ابتهالات النقشبندي',
              subtitle: isPlaying ? 'جاري التشغيل' : 'قصة صوتية',
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF0A3D8F), fbBlue],
              ),
              icon: isPlaying
                  ? Icons.graphic_eq_rounded
                  : Icons.music_note_rounded,
              badgeText: isPlaying ? 'مباشر' : 'جديد',
              onTap: onOpenNaqshbandiStory,
            ),
            const SizedBox(width: 8),
            _StoryCard(
              title: 'الأذكار اليومية',
              subtitle: 'الصباح والمساء',
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
              ),
              icon: Icons.auto_stories_rounded,
              onTap: onOpenAdhkarPicker,
            ),
          ],
        ),
      ),
    );
  }
}

class _StoryCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Gradient gradient;
  final IconData icon;
  final String? badgeText;
  final VoidCallback onTap;

  const _StoryCard({
    required this.title,
    required this.subtitle,
    required this.gradient,
    required this.icon,
    this.badgeText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        width: 112,
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Icon(icon, color: Colors.white, size: 18),
                ),
                if (badgeText != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeText!,
                      style: const TextStyle(
                        color: Color(0xFF1877F2),
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
            const Spacer(),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.88),
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FacebookDhikrCard extends StatelessWidget {
  static const fbBlue = Color(0xFF1877F2);
  static const fbTextDark = Color(0xFF050505);
  static const fbTextGrey = Color(0xFF65676B);
  static const fbDivider = Color(0xFFE4E6EB);
  static const readCardBorder = Color(0xFF2E7D32);
  static const readCardBg = Color(0xFFE8F5E9);

  final int index;
  final DhikrItem item;
  final int remaining;
  final Color accentColor;
  final VoidCallback onDecrement;
  final VoidCallback onResetItem;

  const _FacebookDhikrCard({
    required this.index,
    required this.item,
    required this.remaining,
    required this.accentColor,
    required this.onDecrement,
    required this.onResetItem,
  });

  @override
  Widget build(BuildContext context) {
    final total = item.targetCount <= 0 ? 1 : item.targetCount;
    final doneCount = (total - remaining).clamp(0, total);
    final progress = (doneCount / total).clamp(0.0, 1.0);
    final isDone = remaining == 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDone
              ? readCardBorder.withValues(alpha: 0.55)
              : const Color(0xFFD8DADF),
          width: isDone ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: isDone ? readCardBg : const Color(0xFFF7F8FA),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: isDone ? readCardBorder : accentColor,
                  child: Icon(
                    isDone ? Icons.check_rounded : Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: fbTextDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: fbBlue,
                          ),
                        ],
                      ),
                      Text(
                        '#${index + 1} • ${item.countLabel}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: fbTextGrey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'إعادة عداد هذا الذكر',
                  onPressed: onResetItem,
                  icon: const Icon(Icons.replay_rounded, size: 19),
                  color: fbTextGrey,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: SelectableText(
              item.text,
              style: const TextStyle(
                fontSize: 17.5,
                height: 1.9,
                color: fbTextDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: fbDivider,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isDone ? readCardBorder : accentColor,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: fbDivider),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: isDone ? null : onDecrement,
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDone ? readCardBorder : accentColor,
                  disabledBackgroundColor: readCardBorder,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isDone
                          ? Icons.done_all_rounded
                          : Icons.touch_app_rounded,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      isDone
                          ? 'اكتمل ($total/$total)'
                          : 'المتبقي: $remaining  •  من $total',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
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
}
