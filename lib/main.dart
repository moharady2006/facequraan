import 'dart:convert';
import 'dart:typed_data';
import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'adhkar_data.dart';
import 'about_app_page.dart';
import 'services/daily_quran_notification_service.dart';
import 'services/quran_background_audio_handler.dart';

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

  await DailyQuranNotificationService.instance.init(
    onNotificationTap: (response) {
      if (response.payload == 'daily_5_ayahs') {
        QuranFeedPage.requestOpenNextUnreadPost();
      }
    },
  );

  final launchPayload =
      await DailyQuranNotificationService.instance.getLaunchPayload();
  if (launchPayload == 'daily_5_ayahs') {
    QuranFeedPage.requestOpenNextUnreadPost();
  }

  await DailyQuranNotificationService.instance.scheduleDailyFiveAyahReminder(
    hour: 9,
    minute: 0,
  );

  runApp(const FaceQuranApp());
}

class FaceQuranApp extends StatelessWidget {
  const FaceQuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: faceQuranNavigatorKey,
      title: 'facequran',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF1877F2),
        scaffoldBackgroundColor: const Color(0xFFF0F2F5),
        fontFamily: 'Cairo',
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: AuthEntryGate(),
      ),
    );
  }
}

class AuthEntryGate extends StatefulWidget {
  const AuthEntryGate({super.key});

  @override
  State<AuthEntryGate> createState() => _AuthEntryGateState();
}

class _AuthEntryGateState extends State<AuthEntryGate> {
  static const _kRememberLogin = 'auth_remember_login_v1';
  static const _kSessionActive = 'auth_session_active_v1';

  bool _loading = true;
  bool _authenticated = false;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool(_kRememberLogin) ?? false;
    final active = prefs.getBool(_kSessionActive) ?? false;
    if (!mounted) return;
    setState(() {
      _authenticated = remember && active;
      _loading = false;
    });
  }

  Future<void> _onAuthenticated(bool remember) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRememberLogin, remember);
    await prefs.setBool(_kSessionActive, true);
    if (!mounted) return;
    setState(() => _authenticated = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF1877F2),
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    if (!_authenticated) {
      return FacebookLoginScreen(onAuthenticated: _onAuthenticated);
    }
    return const QuranFeedPage();
  }
}

class FacebookLoginScreen extends StatefulWidget {
  final Future<void> Function(bool remember) onAuthenticated;
  const FacebookLoginScreen({super.key, required this.onAuthenticated});

  @override
  State<FacebookLoginScreen> createState() => _FacebookLoginScreenState();
}

class _FacebookLoginScreenState extends State<FacebookLoginScreen> {
  static const fbBlue = Color(0xFF1877F2);
  static const _kSavedEmail = 'auth_saved_email_v1';
  static const _kRememberLogin = 'auth_remember_login_v1';

  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _localAuth = LocalAuthentication();

  bool _rememberMe = true;
  bool _canUseBiometrics = false;
  bool _busy = false;
  bool _obscurePass = true;

  @override
  void initState() {
    super.initState();
    _initAuth();
  }

  Future<void> _initAuth() async {
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool(_kRememberLogin) ?? true;
    final savedEmail = prefs.getString(_kSavedEmail) ?? '';
    bool supported = false;
    try {
      supported = await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
    } catch (_) {
      supported = false;
    }
    if (!mounted) return;
    setState(() {
      _rememberMe = remember;
      if (remember && savedEmail.isNotEmpty) _emailCtrl.text = savedEmail;
      _canUseBiometrics = supported;
    });
  }

  Future<void> _loginWithForm() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@') || _passCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل بريد Gmail صحيح وكلمة المرور.')),
      );
      return;
    }
    setState(() => _busy = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRememberLogin, _rememberMe);
    if (_rememberMe) {
      await prefs.setString(_kSavedEmail, email);
      await prefs.setString('user_email', email);
    } else {
      await prefs.remove(_kSavedEmail);
    }
    await widget.onAuthenticated(_rememberMe);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _loginWithBiometrics() async {
    if (!_canUseBiometrics) return;
    setState(() => _busy = true);
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: 'استخدم بصمة الإصبع للدخول إلى facequran',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
      if (ok && mounted) await widget.onAuthenticated(_rememberMe);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر التحقق بالبصمة على هذا الجهاز.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fbBlue,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Text(
                        'facequran',
                        style: TextStyle(
                          color: fbBlue,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _emailCtrl,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني (Gmail)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passCtrl,
                        obscureText: _obscurePass,
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscurePass = !_obscurePass),
                            icon: Icon(
                              _obscurePass
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                          ),
                        ),
                      ),
                      CheckboxListTile(
                        value: _rememberMe,
                        onChanged: (v) =>
                            setState(() => _rememberMe = v ?? false),
                        title: const Text('حفظ بيانات الدخول'),
                      ),
                      ElevatedButton(
                        onPressed: _busy ? null : _loginWithForm,
                        child: const Text('تسجيل الدخول'),
                      ),
                      if (_canUseBiometrics)
                        TextButton.icon(
                          onPressed: _busy ? null : _loginWithBiometrics,
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('الدخول ببصمة الإصبع'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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

String _normalizeArabic(String input) {
  var s = toEnglishNumbers(input);
  s = s.replaceAll(
    RegExp(
      r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E8\u06EA-\u06ED]',
    ),
    '',
  );
  s = s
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
  return s;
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
    everyAyahFolder: 'Ahmed_ibn_Ali_al-Ajamy_128kbps',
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
  }) {
    final code = '${_pad3(surahNumber)}${_pad3(ayahNumber)}';
    return 'https://everyayah.com/data/${reciter.everyAyahFolder}/$code.mp3';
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

  Future<void> playAyah({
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

  Future<void> stop() async {
    if (quranAudioHandler != null) {
      await quranAudioHandler!.stop();
      return;
    }
    await player.stop();
  }

  Future<void> dispose() async => player.dispose();
}

class QuranAyahItem {
  final int numberInSurah;
  final String text;
  const QuranAyahItem({required this.numberInSurah, required this.text});
}

class QuranPost {
  final String id;
  final int surahNumber;
  final String surahName;
  final String revelationType;
  final int juzNumber;
  final int pageNumber;
  final int fromAyah;
  final int toAyah;
  final List<QuranAyahItem> ayahs;
  final String normalizedSearchText;

  const QuranPost({
    required this.id,
    required this.surahNumber,
    required this.surahName,
    required this.revelationType,
    required this.juzNumber,
    required this.pageNumber,
    required this.fromAyah,
    required this.toAyah,
    required this.ayahs,
    required this.normalizedSearchText,
  });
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
  static const fbBg = Color(0xFFF0F2F5);
  static const fbTextDark = Color(0xFF050505);
  static const fbDivider = Color(0xFFCED0D4);
  static const readCardBorder = Color(0xFF2E7D32);

  final ScrollController _feedScrollController = ScrollController();
  final QuranAudioController _audio = QuranAudioController();
  final TextEditingController _wordSearchCtrl = TextEditingController();

  List<QuranPost> _allPosts = [];
  List<QuranPost> _displayPosts = [];
  List<MapEntry<int, String>> _surahIndex = const [];
  final Map<int, List<dynamic>> _tafsirCache = {};

  QuranReciter _selectedReciter = quranReciters.first;
  int? _pinnedStartSurahNumber;
  bool _showSearchBar = false;
  bool _showSurahIndexSheet = false;

  String? _activePostId;
  int? _activePostIndex;
  int _queueIndexInPost = 0;
  int? _activeAyahNumber;
  bool _isAdvancingQueue = false;
  bool _isAudioLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    quranAudioHandler?.onSkipNextCallback = () => _playNextPost();
    quranAudioHandler?.onSkipPreviousCallback = () => _playPreviousPost();
    quranAudioHandler?.onStopCallback = () => _stopAudio();
    quranAudioHandler?.onTrackCompletedCallback = () => _playNextInPostQueue();

    _audio.player.onPlayerComplete.listen((_) async {
      if (quranAudioHandler == null) {
        await _playNextInPostQueue();
      }
    });

    _loadQuran();
  }

  // لا نوقف الصوت عند قفل الشاشة أو الخروج للخلفية
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {}

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _feedScrollController.dispose();
    _wordSearchCtrl.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _loadQuran() async {
    final rawJson = await rootBundle.loadString('lib/assets/quran_uthmani.json');
    final decoded = json.decode(rawJson);
    final rawSurahs = (decoded['data']?['surahs'] ?? decoded['surahs']) as List;

    final Map<int, String> indexMap = {};
    final List<QuranPost> posts = [];

    for (final surah in rawSurahs) {
      final int sNum = int.tryParse(surah['number'].toString()) ?? 1;
      final String sName = surah['name']?.toString() ?? '';
      indexMap[sNum] = sName;
      final String revType = surah['revelationType']?.toString() ?? 'مكية';
      final List ayahs = surah['ayahs'] as List;

      final Map<int, List<QuranAyahItem>> byPage = {};
      final Map<int, int> juzByPage = {};
      for (final a in ayahs) {
        final int page = int.tryParse(a['page'].toString()) ?? 1;
        final int juz = int.tryParse(a['juz'].toString()) ?? 1;
        final int numInSurah = int.tryParse(a['numberInSurah'].toString()) ?? 1;
        final String text = a['text']?.toString() ?? '';
        byPage.putIfAbsent(page, () => []).add(
              QuranAyahItem(numberInSurah: numInSurah, text: text),
            );
        juzByPage[page] = juz;
      }

      final pages = byPage.keys.toList()..sort();
      for (final p in pages) {
        final list = byPage[p]!;
        final combined = list.map((x) => x.text).join(' ');
        posts.add(
          QuranPost(
            id: 'p${p}_s$sNum',
            surahNumber: sNum,
            surahName: sName,
            revelationType: revType,
            juzNumber: juzByPage[p] ?? 1,
            pageNumber: p,
            fromAyah: list.first.numberInSurah,
            toAyah: list.last.numberInSurah,
            ayahs: list,
            normalizedSearchText: _normalizeArabic(combined),
          ),
        );
      }
    }

    final sortedIndex = indexMap.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    if (!mounted) return;
    setState(() {
      _allPosts = posts;
      _surahIndex = sortedIndex;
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
      list = list
          .where((p) =>
              p.normalizedSearchText.contains(q) ||
              _normalizeArabic(p.surahName).contains(q))
          .toList();
    }
    setState(() => _displayPosts = _buildOrderedFeedPosts(list));
  }

  void _openSurahIndexAndSearch() {
    setState(() {
      _showSearchBar = true;
      _showSurahIndexSheet = true;
    });
    _showQuranIndexModal();
  }

  void _selectSurahFromIndex(int? surahNumber) {
    setState(() {
      _pinnedStartSurahNumber = surahNumber;
      _showSurahIndexSheet = false;
    });
    _applyFeedOrderAndSearch();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_feedScrollController.hasClients) return;
      _feedScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  void _showQuranIndexModal() {
    final searchCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final raw = searchCtrl.text.trim();
          final norm = _normalizeArabic(raw);
          final numQ = toEnglishNumbers(raw);

          final items = _surahIndex.where((entry) {
            if (raw.isEmpty) return true;
            return _normalizeArabic(entry.value).contains(norm) ||
                entry.key.toString() == numQ;
          }).toList();

          return Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.78,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Row(
                        children: [
                          const Icon(Icons.menu_book_rounded, color: fbBlue),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'فهرس المصحف (114 سورة)',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: fbTextDark,
                              ),
                            ),
                          ),
                          if (_pinnedStartSurahNumber != null)
                            TextButton(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _selectSurahFromIndex(null);
                              },
                              child: const Text('الترتيب الأصلي'),
                            ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: searchCtrl,
                        autofocus: true,
                        onChanged: (_) => setModalState(() {}),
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
                    const SizedBox(height: 8),
                    const Divider(height: 1, color: fbDivider),
                    Expanded(
                      child: ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1, color: fbDivider),
                        itemBuilder: (_, i) {
                          final entry = items[i];
                          final firstPost = _allPosts.firstWhere(
                            (p) => p.surahNumber == entry.key,
                            orElse: () => _allPosts.first,
                          );
                          final selected = _pinnedStartSurahNumber == entry.key;
                          return ListTile(
                            selected: selected,
                            selectedTileColor: const Color(0xFFE7F3FF),
                            leading: CircleAvatar(
                              backgroundColor: selected
                                  ? fbBlue
                                  : const Color(0xFFE8F5E9),
                              child: Text(
                                '${entry.key}',
                                style: TextStyle(
                                  color: selected ? Colors.white : readCardBorder,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Text(
                              entry.value,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${firstPost.revelationType} • تبدأ من صفحة ${firstPost.pageNumber} • الجزء ${firstPost.juzNumber}',
                            ),
                            trailing: const Icon(
                              Icons.north_west_rounded,
                              color: fbBlue,
                            ),
                            onTap: () {
                              Navigator.pop(ctx);
                              _selectSurahFromIndex(entry.key);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      searchCtrl.dispose();
      if (mounted) setState(() => _showSurahIndexSheet = false);
    });
  }

  Future<void> _stopAudio() async {
    _isAdvancingQueue = false;
    await _audio.stop();
    if (!mounted) return;
    setState(() {
      _activePostId = null;
      _activePostIndex = null;
      _queueIndexInPost = 0;
      _activeAyahNumber = null;
      _isAudioLoading = false;
    });
  }

  Future<void> _jumpToPostIndex(int targetIndex) async {
    if (targetIndex < 0 || targetIndex >= _displayPosts.length) return;
    final post = _displayPosts[targetIndex];
    if (post.ayahs.isEmpty) return;

    _isAdvancingQueue = true;
    setState(() {
      _activePostId = post.id;
      _activePostIndex = targetIndex;
      _queueIndexInPost = 0;
      _activeAyahNumber = post.ayahs.first.numberInSurah;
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
    if (!_isAdvancingQueue || _activeAyahNumber == null) return;
    for (final reciter in _buildFallbackReciters()) {
      if (!_isAdvancingQueue) return;
      try {
        final url = _audio.ayahUrl(
          reciter: reciter,
          surahNumber: post.surahNumber,
          ayahNumber: _activeAyahNumber!,
        );
        await _audio.playAyah(
          url: url,
          title:
              '${post.surahName} • ص ${post.pageNumber} • آية $_activeAyahNumber',
          artist: reciter.nameAr,
        );
        if (!mounted || !_isAdvancingQueue) return;
        setState(() => _isAudioLoading = false);
        return;
      } catch (_) {}
    }
    await _stopAudio();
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

    if (_activePostIndex! + 1 < _displayPosts.length) {
      await _jumpToPostIndex(_activePostIndex! + 1);
    } else {
      await _stopAudio();
    }
  }

  Future<void> _showTafsir(QuranPost post) async {
    List<dynamic> surahAyahs;
    if (_tafsirCache.containsKey(post.surahNumber)) {
      surahAyahs = _tafsirCache[post.surahNumber]!;
    } else {
      final res = await http.get(
        Uri.parse(
          'https://api.alquran.cloud/v1/surah/${post.surahNumber}/ar.muyassar',
        ),
      );
      if (res.statusCode != 200) return;
      surahAyahs = json.decode(res.body)['data']['ayahs'] as List;
      _tafsirCache[post.surahNumber] = surahAyahs;
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'التفسير الميسر • ${post.surahName} (ص ${post.pageNumber})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            const Divider(),
            for (final a in post.ayahs)
              if (a.numberInSurah - 1 < surahAyahs.length)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    '(${a.numberInSurah}) ${surahAyahs[a.numberInSurah - 1]['text']}',
                    style: const TextStyle(fontSize: 15.5, height: 1.7),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activePost = (_activePostIndex != null &&
            _activePostIndex! >= 0 &&
            _activePostIndex! < _displayPosts.length)
        ? _displayPosts[_activePostIndex!]
        : null;

    return Scaffold(
      backgroundColor: fbBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text(
          'facequran',
          style: TextStyle(color: fbBlue, fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            tooltip: 'فهرس المصحف والبحث عن السورة',
            icon: const Icon(Icons.menu_book_rounded, color: fbBlue),
            onPressed: _openSurahIndexAndSearch,
          ),
          DropdownButton<QuranReciter>(
            value: _selectedReciter,
            underline: const SizedBox.shrink(),
            onChanged: (r) async {
              if (r == null) return;
              setState(() => _selectedReciter = r);
              if (activePost != null && _isAdvancingQueue) {
                await _playCurrentQueuedAyah(activePost);
              }
            },
            items: quranReciters
                .map((r) => DropdownMenuItem(value: r, child: Text(r.nameAr)))
                .toList(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_showSearchBar)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: TextField(
                controller: _wordSearchCtrl,
                readOnly: true,
                onTap: _openSurahIndexAndSearch,
                decoration: InputDecoration(
                  hintText: 'اضغط لفتح فهرس السور والبحث عن السورة...',
                  prefixIcon: const Icon(Icons.search, color: fbBlue),
                  filled: true,
                  fillColor: fbBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          if (_pinnedStartSurahNumber != null && !_showSurahIndexSheet)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Align(
                alignment: Alignment.centerRight,
                child: Chip(
                  label: Text(
                    'البدء من: ${_surahIndex.firstWhere((e) => e.key == _pinnedStartSurahNumber, orElse: () => const MapEntry(1, 'الفاتحة')).value}',
                  ),
                  onDeleted: () => _selectSurahFromIndex(null),
                ),
              ),
            ),
          if (_activePostId != null)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  if (_isAudioLoading)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(Icons.volume_up, color: fbBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activePost != null
                          ? '${activePost.surahName} • ص ${activePost.pageNumber} • آية $_activeAyahNumber'
                          : 'جاري التشغيل...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: _playPreviousPost,
                    icon: const Icon(Icons.skip_previous),
                  ),
                  IconButton(
                    onPressed: _playNextPost,
                    icon: const Icon(Icons.skip_next),
                  ),
                  TextButton(
                    onPressed: _stopAudio,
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
                return Card(
                  margin: const EdgeInsets.all(8),
                  child: ListTile(
                    title: Text('صفحة ${post.pageNumber} • ${post.surahName}'),
                    subtitle: Text(
                      post.ayahs
                          .map((a) => '${a.text} (${a.numberInSurah})')
                          .join(' '),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.menu_book_outlined),
                          onPressed: () => _showTafsir(post),
                        ),
                        IconButton(
                          icon: Icon(
                            isPlaying ? Icons.stop_circle : Icons.headphones,
                            color: isPlaying ? fbBlue : Colors.grey,
                          ),
                          onPressed: () =>
                              isPlaying ? _stopAudio() : _jumpToPostIndex(index),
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
