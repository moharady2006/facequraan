import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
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

final GlobalKey<NavigatorState> faceQuranNavigatorKey =
    GlobalKey<NavigatorState>();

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

// استبدل الروابط بروابط MP3 مستقرة وموثوقة قبل النشر.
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
  ProphetStory(
    id: 'nuh',
    title: 'قصة نوح عليه السلام',
    prophetName: 'نوح عليه السلام',
    summary: 'الدعوة الطويلة، بناء السفينة، والطوفان.',
    fullText:
        'لبث نوح عليه السلام في قومه يدعوهم إلى توحيد الله، فلما كذبوه أمره الله بصناعة السفينة، فنجا هو ومن آمن معه وأغرق الله المكذبين.',
    audioUrl: 'https://example.com/prophets/nuh.mp3',
    durationLabel: '١٨ دقيقة',
  ),
  ProphetStory(
    id: 'ibrahim',
    title: 'قصة إبراهيم عليه السلام',
    prophetName: 'إبراهيم عليه السلام',
    summary: 'إقامة الحجة، الابتلاء بالنار، وبناء الكعبة.',
    fullText:
        'جادل إبراهيم قومه بالحكمة والبرهان، وصبر على أذاهم، ثم رفع القواعد من البيت هو وابنه إسماعيل عليهما السلام.',
    audioUrl: 'https://example.com/prophets/ibrahim.mp3',
    durationLabel: '٢٢ دقيقة',
  ),
  ProphetStory(
    id: 'yusuf',
    title: 'قصة يوسف عليه السلام',
    prophetName: 'يوسف عليه السلام',
    summary: 'الرؤيا، الصبر في الجب والسجن، والتمكين.',
    fullText:
        'ابتُلي يوسف عليه السلام بالبئر ثم الرق ثم السجن، فصبر واستعفف حتى مكّنه الله في الأرض وجمع شمله بأبيه وإخوته.',
    audioUrl: 'https://example.com/prophets/yusuf.mp3',
    durationLabel: '٢٥ دقيقة',
  ),
  ProphetStory(
    id: 'musa',
    title: 'قصة موسى عليه السلام',
    prophetName: 'موسى عليه السلام',
    summary: 'الرسالة، مواجهة فرعون، والنجاة في البحر.',
    fullText:
        'أرسل الله موسى عليه السلام إلى فرعون بآيات بينات، فصبر على التكذيب حتى نجّى الله بني إسرائيل وأغرق فرعون وجنوده.',
    audioUrl: 'https://example.com/prophets/musa.mp3',
    durationLabel: '٢٨ دقيقة',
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
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isCurrent
                            ? fbBlue
                            : (isListened ? readGreen : Colors.transparent),
                        width: isCurrent || isListened ? 1.4 : 0,
                      ),
                    ),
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
                          const SizedBox(height: 4),
                          Text(
                            '${story.summary} • ${story.durationLabel}',
                            style: const TextStyle(
                              color: Color(0xFF65676B),
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            story.fullText,
                            style: const TextStyle(fontSize: 14.5, height: 1.7),
                          ),
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ElevatedButton.icon(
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
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.headphones, color: fbBlue),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              activeStory.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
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
                        activeColor: fbBlue,
                        onChanged: (val) =>
                            _audio.seekTo(Duration(seconds: val.round())),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _formatDuration(_position),
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            _formatDuration(_duration),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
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
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      supported = canCheck || isSupported;
    } catch (_) {
      supported = false;
    }

    if (!mounted) return;
    setState(() {
      _rememberMe = remember;
      if (remember && savedEmail.isNotEmpty) {
        _emailCtrl.text = savedEmail;
      }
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
      if (ok && mounted) {
        await widget.onAuthenticated(_rememberMe);
      }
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'facequran',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'البريد الإلكتروني (Gmail)',
                              prefixIcon: Icon(Icons.email_outlined),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passCtrl,
                            obscureText: _obscurePass,
                            decoration: InputDecoration(
                              labelText: 'كلمة المرور',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePass = !_obscurePass,
                                ),
                                icon: Icon(
                                  _obscurePass
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _rememberMe,
                            activeColor: fbBlue,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text('حفظ بيانات الدخول'),
                            onChanged: (v) =>
                                setState(() => _rememberMe = v ?? false),
                          ),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: fbBlue,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _busy ? null : _loginWithForm,
                              child: const Text('تسجيل الدخول'),
                            ),
                          ),
                          if (_canUseBiometrics) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _loginWithBiometrics,
                                icon: const Icon(Icons.fingerprint),
                                label: const Text('الدخول ببصمة الإصبع'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class QuranFeedPage extends StatefulWidget {
  const QuranFeedPage({super.key});

  static final ValueNotifier<int> openNextUnreadTick = ValueNotifier<int>(0);
  static void requestOpenNextUnreadPost() => openNextUnreadTick.value++;

  @override
  State<QuranFeedPage> createState() => _QuranFeedPageState();
}

class _QuranFeedPageState extends State<QuranFeedPage> {
  final AudioPlayer _quranPlayer = AudioPlayer();
  static const Color fbBlue = Color(0xFF1877F2);

  Future<void> _stopAudio() async {
    await _quranPlayer.stop();
  }

  void _openAdhkarPickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            children: [
              ListTile(
                leading: const Icon(
                  Icons.record_voice_over_rounded,
                  color: fbBlue,
                ),
                title: const Text(
                  'قصص الأنبياء الصوتية',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'استماع مع التفريغ النصي وحفظ ما تم الاستماع إليه',
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ProphetsStoriesPage(
                        onBeforePlayStory: _stopAudio,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _quranPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('facequran'),
        actions: [
          IconButton(
            onPressed: _openAdhkarPickerSheet,
            icon: const Icon(Icons.auto_stories_rounded),
            tooltip: 'قصص الأنبياء الصوتية',
          ),
        ],
      ),
      body: Center(
        child: ElevatedButton.icon(
          onPressed: _openAdhkarPickerSheet,
          style: ElevatedButton.styleFrom(
            backgroundColor: fbBlue,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.headphones),
          label: const Text('فتح قصص الأنبياء الصوتية'),
        ),
      ),
    );
  }
}
