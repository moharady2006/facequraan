import 'dart:convert';
import 'dart:math' as math;
import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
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

  Future<void> disposeHandler() async => _player.dispose();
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
    await prefs.setString('user_email', email);

    final namePart = email.split('@').first;
    final capitalized = namePart.isNotEmpty
        ? '${namePart[0].toUpperCase()}${namePart.substring(1)}'
        : 'محمد';
    if (prefs.getString('user_first_name') == null) {
      await prefs.setString('user_first_name', capitalized);
    }

    if (_rememberMe) {
      await prefs.setString(_kSavedEmail, email);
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

class QuranRadioStation {
  final String name;
  final String reciter;
  final String streamUrl;

  const QuranRadioStation({
    required this.name,
    required this.reciter,
    required this.streamUrl,
  });
}

const List<QuranRadioStation> fallbackQuranRadioStations = [
  QuranRadioStation(
    name: 'إذاعة القرآن الكريم - القاهرة',
    reciter: 'بث مباشر متنوع',
    streamUrl: 'https://stream.radiojar.com/8s5u5tpdtwzuv',
  ),
  QuranRadioStation(
    name: 'إذاعة مشاري العفاسي',
    reciter: 'مشاري راشد العفاسي',
    streamUrl: 'https://backup.qurango.net/radio/mishary_alafasi',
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
      child: CustomPaint(
        painter: _AdhkarArtPainter(kind: kind, color: accentColor),
      ),
    );
  }
}

class _AdhkarArtPainter extends CustomPainter {
  final AdhkarArtKind kind;
  final Color color;

  const _AdhkarArtPainter({required this.kind, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;

    switch (kind) {
      case AdhkarArtKind.morningSun:
        final horizonY = h * 0.68;
        canvas.drawLine(
          Offset(w * 0.16, horizonY),
          Offset(w * 0.84, horizonY),
          stroke,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * 0.5, horizonY), radius: w * 0.22),
          math.pi,
          math.pi,
          false,
          fill,
        );
        for (int i = 0; i < 5; i++) {
          final angle = math.pi + (math.pi / 4) * i;
          canvas.drawLine(
            Offset(
              w * 0.5 + math.cos(angle) * w * 0.28,
              horizonY + math.sin(angle) * w * 0.28,
            ),
            Offset(
              w * 0.5 + math.cos(angle) * w * 0.38,
              horizonY + math.sin(angle) * w * 0.38,
            ),
            stroke,
          );
        }
        break;
      case AdhkarArtKind.eveningMoon:
        canvas.drawArc(
          Rect.fromLTWH(w * 0.24, h * 0.22, w * 0.44, h * 0.44),
          0.55,
          math.pi * 1.45,
          true,
          fill,
        );
        canvas.drawCircle(Offset(w * 0.74, h * 0.28), 2.2, fill);
        canvas.drawCircle(Offset(w * 0.79, h * 0.52), 1.7, fill);
        break;
      case AdhkarArtKind.prayerMihrab:
        final path = Path()
          ..moveTo(w * 0.26, h * 0.82)
          ..lineTo(w * 0.26, h * 0.48)
          ..quadraticBezierTo(w * 0.5, h * 0.15, w * 0.74, h * 0.48)
          ..lineTo(w * 0.74, h * 0.82)
          ..close();
        canvas.drawPath(path, stroke);
        canvas.drawLine(
          Offset(w * 0.18, h * 0.82),
          Offset(w * 0.82, h * 0.82),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.5, h * 0.56), 3.0, fill);
        break;
      case AdhkarArtKind.mountTrack:
        final road = Path()
          ..moveTo(w * 0.16, h * 0.74)
          ..cubicTo(w * 0.36, h * 0.74, w * 0.42, h * 0.36, w * 0.66, h * 0.36)
          ..lineTo(w * 0.80, h * 0.36);
        canvas.drawPath(road, stroke);
        final arrow = Path()
          ..moveTo(w * 0.70, h * 0.26)
          ..lineTo(w * 0.83, h * 0.36)
          ..lineTo(w * 0.70, h * 0.46);
        canvas.drawPath(arrow, stroke);
        canvas.drawCircle(Offset(w * 0.22, h * 0.74), 4.0, fill);
        break;
      case AdhkarArtKind.exitDoor:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.22, h * 0.18, w * 0.38, h * 0.64),
            const Radius.circular(3),
          ),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.48, h * 0.50),
          Offset(w * 0.84, h * 0.50),
          stroke,
        );
        final arrow = Path()
          ..moveTo(w * 0.73, h * 0.39)
          ..lineTo(w * 0.85, h * 0.50)
          ..lineTo(w * 0.73, h * 0.61);
        canvas.drawPath(arrow, stroke);
        break;
      case AdhkarArtKind.enterHome:
        final house = Path()
          ..moveTo(w * 0.50, h * 0.18)
          ..lineTo(w * 0.82, h * 0.44)
          ..lineTo(w * 0.74, h * 0.44)
          ..lineTo(w * 0.74, h * 0.82)
          ..lineTo(w * 0.26, h * 0.82)
          ..lineTo(w * 0.26, h * 0.44)
          ..lineTo(w * 0.18, h * 0.44)
          ..close();
        canvas.drawPath(house, stroke);
        canvas.drawRect(
          Rect.fromLTWH(w * 0.43, h * 0.56, w * 0.14, h * 0.26),
          fill,
        );
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _AdhkarArtPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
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
  final String normalizedSearchText;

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
  static const fbTextGrey = Color(0xFF65676B);
  static const fbDivider = Color(0xFFCED0D4);
  static const readCardBorder = Color(0xFF2E7D32);
  static const readCardBg = Color(0xFFE8F5E9);
  static const readCardHeader = Color(0xFFC8E6C9);
  static const readCardText = Color(0xFF1B5E20);

  final ScrollController _feedScrollController = ScrollController();
  final QuranAudioController _audio = QuranAudioController();
  final TextEditingController _wordSearchCtrl = TextEditingController();
  final Map<String, GlobalKey> _postCardKeys = {};

  List<QuranPost> _allPosts = [];
  List<QuranPost> _displayPosts = [];
  List<MapEntry<int, String>> _surahIndex = const [];
  final Map<int, List<dynamic>> _tafsirCache = {};
  final Map<String, int> _adhkarRemaining = {};
  final Set<String> _readPostIds = {};
  final Map<String, List<String>> _archiveMp3Cache = {};

  List<QuranRadioStation> _radioStations = List.of(fallbackQuranRadioStations);
  bool _loadingRadios = false;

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
  bool _rememberLogin = true;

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
      items: morningAdhkar,
      accentColor: fbBlue,
      artKind: AdhkarArtKind.morningSun,
    ),
    AdhkarGroupSpec(
      prefix: 'evening',
      title: 'أذكار المساء',
      subtitle: 'سكينة الليل',
      items: eveningAdhkar,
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

  GlobalKey _keyForPost(String postId) {
    return _postCardKeys.putIfAbsent(postId, () => GlobalKey());
  }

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

    _initAdhkarCounters();
    _loadUserSession();
    _loadQuran();
    _fetchLiveRadioStations();
  }

  Future<void> _loadUserSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _rememberLogin = prefs.getBool('auth_remember_login_v1') ?? true;
      _userEmail = prefs.getString('user_email') ??
          prefs.getString('auth_saved_email_v1') ??
          '';
      _userFirstName = prefs.getString('user_first_name') ?? 'محمد';
      _userLastName = prefs.getString('user_last_name') ?? '';
      _userPhotoBase64 = prefs.getString('user_photo_base64');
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
    });
  }

  Future<void> _logoutToLoginScreen() async {
    await _stopAudio();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auth_session_active_v1', false);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const Directionality(
          textDirection: TextDirection.rtl,
          child: AuthEntryGate(),
        ),
      ),
      (_) => false,
    );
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

  void _openReadStatsSheet() {
    final stats = _computeReadingStats();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.72,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.notifications_active_rounded,
                        color: fbBlue,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'ملخص القراءة',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: fbTextDark,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const Divider(color: fbDivider),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _StatBox(
                          label: 'السور المقروءة',
                          value: toArabicIndicNumbers(stats.surahs.length),
                          color: fbBlue,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _StatBox(
                          label: 'عدد الصفحات',
                          value: toArabicIndicNumbers(stats.pagesCount),
                          color: readCardBorder,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _StatBox(
                          label: 'عدد الأجزاء',
                          value: toArabicIndicNumbers(stats.juzCount),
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
                          return ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.check_circle_rounded,
                              color: readCardBorder,
                            ),
                            title: Text(
                              'صفحة ${toArabicIndicNumbers(p.pageNumber)} • ${p.surahsOnPage.join('، ')}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              'الجزء ${toArabicIndicNumbers(p.juzNumber)}',
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openAppAboutSheet() {
    const email = 'moharady2006@gmail.com';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7F3FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.menu_book_rounded,
                        color: fbBlue,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'عن تطبيق فيس قرءان',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: fbTextDark,
                            ),
                          ),
                          Text(
                            'facequran • صدقة جارية ومجانية',
                            style: TextStyle(
                              fontSize: 12,
                              color: fbTextGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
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
                        'هذا التطبيق (فيس قرءان) تطبيق مجاني خالص لوجه الله تعالى، ومسموح لجميع المسلمين استخدامه ونشره والانتفاع به.',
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
                      Row(
                        children: const [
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
                          border: Border.all(
                            color: fbBlue.withValues(alpha: 0.35),
                          ),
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
        ),
      ),
    );
  }

  void _openProfileDialog() {
    final firstCtrl = TextEditingController(text: _userFirstName);
    final lastCtrl = TextEditingController(text: _userLastName);
    final emailCtrl = TextEditingController(text: _userEmail);
    String? tempPhotoB64 = _userPhotoBase64;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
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

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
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
                    Row(
                      children: [
                        const Icon(Icons.person_outline, color: fbBlue),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'معلومات تسجيل بياناتي',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: fbTextDark,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const Divider(),
                    const SizedBox(height: 10),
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
                      child: const Text('حفظ التعديلات'),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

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

  Future<void> _fetchLiveRadioStations() async {
    if (_loadingRadios) return;
    setState(() => _loadingRadios = true);
    try {
      final res = await http
          .get(
            Uri.parse('https://www.mp3quran.net/api/v3/radios?language=ar'),
            headers: const {'User-Agent': 'facequran/1.0'},
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final decoded = json.decode(res.body) as Map<String, dynamic>;
        final radios = (decoded['radios'] as List? ?? const [])
            .map((item) {
              final map = item as Map<String, dynamic>;
              final url = (map['url'] ?? '').toString().trim();
              final name = (map['name'] ?? '').toString().trim();
              if (url.isEmpty || name.isEmpty) return null;
              return QuranRadioStation(
                name: name,
                reciter: 'بث مباشر • MP3Quran',
                streamUrl: url,
              );
            })
            .whereType<QuranRadioStation>()
            .toList();

        if (radios.isNotEmpty && mounted) {
          setState(() => _radioStations = radios);
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingRadios = false);
    }
  }

  Future<void> _playRadioStation(QuranRadioStation station) async {
    _isAdvancingQueue = false;
    setState(() {
      _activePostId = null;
      _activePostIndex = null;
      _activeAyahNumber = null;
      _activeStoryTitle = null;
      _activeRadioTitle = station.name;
      _isAudioLoading = true;
    });

    try {
      await _audio.playMedia(
        url: station.streamUrl,
        title: station.name,
        artist: station.reciter,
      );
      if (!mounted) return;
      setState(() => _isAudioLoading = false);
    } catch (e) {
      await _stopAudio();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تشغيل ${station.name}: $e')),
      );
    }
  }

  void _openQuranRadioSheet() {
    if (_radioStations.length <= fallbackQuranRadioStations.length) {
      _fetchLiveRadioStations();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.68,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.radio_rounded, color: fbBlue),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'إذاعة القرآن الكريم',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: fbTextDark,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'تحديث المحطات',
                          onPressed: _loadingRadios
                              ? null
                              : () async {
                                  await _fetchLiveRadioStations();
                                  setModalState(() {});
                                },
                          icon: _loadingRadios
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: fbDivider),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _radioStations.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final station = _radioStations[i];
                        final isPlaying = _activeRadioTitle == station.name;
                        return Card(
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
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(station.reciter),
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
                                  await _playRadioStation(station);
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
              ),
            ),
          ),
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
                headers: const {'User-Agent': 'facequran/1.0'},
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
      await _stopAudio();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل تشغيل الحلقة: $e')),
      );
    }
  }

  void _openProphetStoriesSheet() {
    final stories = [...prophetStoriesAudio]
      ..sort((a, b) => a.order.compareTo(b.order));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Directionality(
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
                        const Icon(Icons.headphones_rounded, color: fbBlue),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'قصص الأنبياء صوتياً',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: fbTextDark,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: fbDivider),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: stories.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final story = stories[i];
                        final isPlaying = _activeStoryTitle == story.prophetName;
                        return Card(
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
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${story.episodeTitle}\n${story.summary}\n${story.narratorName} • ${story.sourceName}',
                            ),
                            isThreeLine: true,
                            trailing: IconButton(
                              icon: Icon(
                                isPlaying
                                    ? Icons.stop_circle
                                    : Icons.headphones,
                                color: isPlaying
                                    ? Colors.red
                                    : (story.isPlayable ? fbBlue : Colors.grey),
                              ),
                              onPressed: () async {
                                if (isPlaying) {
                                  await _stopAudio();
                                } else {
                                  await _playProphetStoryAudio(story);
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
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openAdhkarPickerSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.auto_stories_rounded, color: fbBlue),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'جميع الأذكار',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: fbTextDark,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const Divider(color: fbDivider),
                const SizedBox(height: 6),
                Flexible(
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
                                  color: group.accentColor.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$completed/${group.items.length}',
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAdhkarStory(AdhkarGroupSpec group) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final items = group.items;
          final completed = List.generate(items.length, (i) {
            final rem = _adhkarRemaining['${group.prefix}_$i'] ??
                items[i].targetCount;
            return rem == 0 ? 1 : 0;
          }).fold(0, (a, b) => a + b);

          return Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.82,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          AdhkarIllustrationBadge(
                            kind: group.artKind,
                            accentColor: group.accentColor,
                            size: 46,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${group.title} ($completed/${items.length})',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: group.accentColor,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              setState(() {
                                for (int i = 0; i < items.length; i++) {
                                  _adhkarRemaining['${group.prefix}_$i'] =
                                      items[i].targetCount;
                                }
                              });
                              setModalState(() {});
                            },
                            icon: const Icon(Icons.refresh),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      const Divider(color: fbDivider),
                      Expanded(
                        child: ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (_, i) {
                            final item = items[i];
                            final key = '${group.prefix}_$i';
                            final rem =
                                _adhkarRemaining[key] ?? item.targetCount;
                            final isDone = rem == 0;

                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDone
                                    ? readCardBg
                                    : const Color(0xFFF7F9FC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isDone
                                      ? readCardBorder
                                      : group.accentColor.withValues(
                                          alpha: 0.35,
                                        ),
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
                                    height: 42,
                                    child: ElevatedButton(
                                      onPressed: isDone
                                          ? null
                                          : () {
                                              setState(() {
                                                _adhkarRemaining[key] = rem - 1;
                                              });
                                              setModalState(() {});
                                            },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: isDone
                                            ? readCardBorder
                                            : group.accentColor,
                                        foregroundColor: Colors.white,
                                      ),
                                      child: Text(
                                        isDone
                                            ? 'اكتمل (0)'
                                            : 'عداد القراءة: $rem',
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
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _loadQuran() async {
    final rawJson = await rootBundle.loadString('lib/assets/quran_uthmani.json');
    final decoded = json.decode(rawJson);
    final rawSurahs = (decoded['data']?['surahs'] ?? decoded['surahs']) as List;

    final Map<int, String> indexMap = {};
    final Map<int, List<QuranAyahItem>> ayahsByPage = {};
    final Map<int, int> juzByPage = {};
    final Map<int, String> revTypeByPage = {};
    final Map<int, List<String>> surahsOnPageMap = {};

    for (final surah in rawSurahs) {
      final int sNum = int.tryParse(surah['number'].toString()) ?? 1;
      final String sName = surah['name']?.toString() ?? '';
      indexMap[sNum] = sName;
      final String revType = surah['revelationType']?.toString() ?? 'مكية';
      final List ayahs = surah['ayahs'] as List;

      for (final a in ayahs) {
        final int page = int.tryParse(a['page'].toString()) ?? 1;
        final int juz = int.tryParse(a['juz'].toString()) ?? 1;
        final int numInSurah = int.tryParse(a['numberInSurah'].toString()) ?? 1;
        final String text = a['text']?.toString() ?? '';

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
      final surahNames = surahsOnPageMap[p] ?? [first.surahName];
      final combinedText = list.map((x) => '${x.surahName} ${x.text}').join(' ');

      posts.add(
        QuranPost(
          id: 'page_$p',
          surahNumber: first.surahNumber,
          surahName: first.surahName,
          surahsOnPage: surahNames,
          revelationType: revTypeByPage[p] ?? 'مكية',
          juzNumber: juzByPage[p] ?? 1,
          pageNumber: p,
          fromAyah: first.numberInSurah,
          toAyah: last.numberInSurah,
          ayahs: list,
          normalizedSearchText: _normalizeArabic(combinedText),
        ),
      );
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
              p.surahsOnPage.any((s) => _normalizeArabic(s).contains(q)))
          .toList();
    }
    setState(() => _displayPosts = _buildOrderedFeedPosts(list));
  }

  void _openSurahIndexAndSearch() {
    if (_isIndexSheetOpen || !mounted) return;
    setState(() {
      _showSearchBar = true;
      _isIndexSheetOpen = true;
    });

    showModalBottomSheet<int?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _QuranIndexSheet(
        surahIndex: _surahIndex,
        allPosts: _allPosts,
        selectedSurahNumber: _pinnedStartSurahNumber,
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
        duration: const Duration(milliseconds: 300),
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
          duration: const Duration(milliseconds: 450),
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
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOutCubic,
        );
      }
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
      _activeStoryTitle = null;
      _activeRadioTitle = null;
      _isAudioLoading = false;
    });
  }

  Future<void> _jumpToPostIndex(int targetIndex) async {
    if (targetIndex < 0 || targetIndex >= _displayPosts.length) return;
    final post = _displayPosts[targetIndex];
    if (post.ayahs.isEmpty) return;

    _isAdvancingQueue = true;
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
      if (!_isAdvancingQueue) return;
      try {
        final url = _audio.ayahUrl(
          reciter: reciter,
          surahNumber: currentAyah.surahNumber,
          ayahNumber: currentAyah.numberInSurah,
        );
        await _audio.playMedia(
          url: url,
          title:
              '${currentAyah.surahName} • ص ${post.pageNumber} • آية ${currentAyah.numberInSurah}',
          artist: reciter.nameAr,
        );
        if (!mounted || !_isAdvancingQueue) return;
        setState(() {
          _activeAyahNumber = currentAyah.numberInSurah;
          _isAudioLoading = false;
        });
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

    final nextPostIndex = _activePostIndex! + 1;
    if (nextPostIndex < _displayPosts.length) {
      await _jumpToPostIndex(nextPostIndex);
    } else {
      await _stopAudio();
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
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'التفسير الميسر • صفحة ${post.pageNumber} (الجزء ${post.juzNumber})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            const Divider(),
            for (final a in post.ayahs)
              if (_tafsirCache[a.surahNumber] != null &&
                  a.numberInSurah - 1 < _tafsirCache[a.surahNumber]!.length)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    '${a.surahName} (${a.numberInSurah}): ${_tafsirCache[a.surahNumber]![a.numberInSurah - 1]['text']}',
                    style: const TextStyle(fontSize: 15.5, height: 1.7),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildMushafPageBody(QuranPost post, bool isPlaying, bool isRead) {
    final spans = <InlineSpan>[];
    for (int i = 0; i < post.ayahs.length; i++) {
      final ayah = post.ayahs[i];
      final isCurrentAyah = isPlaying && _queueIndexInPost == i;

      if (i > 0 && post.ayahs[i - 1].surahNumber != ayah.surahNumber) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
              decoration: BoxDecoration(
                color: isRead ? readCardHeader : fbBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isRead ? readCardBorder : fbDivider,
                ),
              ),
              child: Text(
                ayah.surahName,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: isRead ? readCardText : fbTextDark,
                ),
              ),
            ),
          ),
        );
      }

      spans.add(
        TextSpan(
          text: '${ayah.text} ',
          style: TextStyle(
            backgroundColor: isCurrentAyah ? const Color(0xFFDDEFD8) : null,
          ),
        ),
      );
      spans.add(
        TextSpan(
          text: '﴿${toArabicIndicNumbers(ayah.numberInSurah)}﴾ ',
          style: TextStyle(
            color: isRead ? readCardBorder : fbBlue,
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      decoration: BoxDecoration(
        color: isRead ? readCardBg : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isRead ? readCardBorder : fbDivider,
          width: isRead ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: isRead ? readCardHeader : fbBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(11),
              ),
              border: Border(
                bottom: BorderSide(
                  color: isRead ? readCardBorder : fbDivider,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  post.surahsOnPage.join(' • '),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: isRead ? readCardText : fbTextDark,
                  ),
                ),
                Text(
                  'الجزء ${toArabicIndicNumbers(post.juzNumber)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isRead ? readCardBorder : fbTextGrey,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: RichText(
              textAlign: TextAlign.justify,
              textDirection: TextDirection.rtl,
              text: TextSpan(
                style: TextStyle(
                  fontSize: 22.5,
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
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isRead
                      ? readCardBorder.withValues(alpha: 0.4)
                      : fbDivider,
                ),
              ),
            ),
            child: Center(
              child: Text(
                '— ${toArabicIndicNumbers(post.pageNumber)} —',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: isRead ? readCardBorder : fbTextGrey,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopNavTabs() {
    final readSurahsCount = _computeReadingStats().surahs.length;

    final tabs = [
      (Icons.home_rounded, 0, () {
        setState(() => _selectedTopTab = 0);
        if (_feedScrollController.hasClients) {
          _feedScrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      }),
      (Icons.group_outlined, 1, () {
        setState(() => _selectedTopTab = 1);
        _openAdhkarPickerSheet();
      }),
      (Icons.ondemand_video_rounded, 2, () {
        setState(() => _selectedTopTab = 2);
        _openProphetStoriesSheet();
      }),
      (Icons.radio_rounded, 3, () {
        setState(() => _selectedTopTab = 3);
        _openQuranRadioSheet();
      }),
      (Icons.notifications_none_rounded, 4, () {
        setState(() => _selectedTopTab = 4);
        _openReadStatsSheet();
      }),
    ];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          for (final t in tabs)
            Expanded(
              child: InkWell(
                onTap: t.$3,
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: _selectedTopTab == t.$2
                            ? fbBlue
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        t.$1,
                        size: 25,
                        color: _selectedTopTab == t.$2 ? fbBlue : fbTextGrey,
                      ),
                      if (t.$2 == 4 && readSurahsCount > 0)
                        Positioned(
                          top: -4,
                          right: -8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: readCardBorder,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              toArabicIndicNumbers(readSurahsCount),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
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

  Widget _buildStoriesRow() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      child: SizedBox(
        height: 185,
        child: Row(
          children: [
            Expanded(
              child: _StoryAdhkarCard(
                title: 'أذكار الصباح',
                subtitle: 'حصن اليوم',
                colors: const [Color(0xFF2F80ED), Color(0xFF1565C0)],
                icon: Icons.wb_sunny_rounded,
                onTap: () => _openAdhkarStory(_adhkarGroups[0]),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StoryAdhkarCard(
                title: 'أذكار المساء',
                subtitle: 'سكينة الليل',
                colors: const [Color(0xFF2E7D32), Color(0xFF1B5E20)],
                icon: Icons.nights_stay_rounded,
                onTap: () => _openAdhkarStory(_adhkarGroups[1]),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StoryAdhkarCard(
                title: 'قصص الأنبياء',
                subtitle: 'استماع صوتي',
                colors: const [Color(0xFF6D4C41), Color(0xFF3E2723)],
                icon: Icons.auto_stories_rounded,
                onTap: _openProphetStoriesSheet,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFacebookWhatIsOnYourMindRow() {
    ImageProvider? userPhotoProvider;
    if (_userPhotoBase64 != null) {
      try {
        userPhotoProvider = MemoryImage(base64Decode(_userPhotoBase64!));
      } catch (_) {}
    }

    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        children: [
          GestureDetector(
            onTap: _openProfileDialog,
            child: CircleAvatar(
              radius: 20,
              backgroundColor: const Color(0xFFE7F3FF),
              backgroundImage: userPhotoProvider,
              child: userPhotoProvider == null
                  ? const Icon(Icons.person, color: fbBlue, size: 22)
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: _openSurahIndexAndSearch,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: fbBg,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  'بم تفكر يا $_userFirstName؟',
                  style: const TextStyle(
                    color: fbTextDark,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'إذاعة القرآن الكريم',
                icon: const Icon(
                  Icons.radio_rounded,
                  color: Color(0xFFE4405F),
                  size: 22,
                ),
                onPressed: _openQuranRadioSheet,
              ),
              IconButton(
                tooltip: 'الأذكار وقصص الأنبياء',
                icon: const Icon(
                  Icons.photo_library_rounded,
                  color: Color(0xFF42B72A),
                  size: 20,
                ),
                onPressed: _openAdhkarPickerSheet,
              ),
              IconButton(
                tooltip: 'عن التطبيق',
                icon: const Icon(
                  Icons.info_outline_rounded,
                  color: fbBlue,
                  size: 22,
                ),
                onPressed: _openAppAboutSheet,
              ),
            ],
          ),
        ],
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

    final hasActiveAudio = _activePostId != null ||
        _activeStoryTitle != null ||
        _activeRadioTitle != null;

    return Scaffold(
      backgroundColor: fbBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'facequran',
          style: TextStyle(
            color: fbBlue,
            fontSize: 27,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'فهرس المصحف والبحث عن السورة',
            icon: const Icon(Icons.search, color: fbTextDark),
            onPressed: _openSurahIndexAndSearch,
          ),
          PopupMenuButton<String>(
            tooltip: 'الحساب والقارئ',
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.menu, color: fbTextDark),
            onSelected: (value) async {
              if (value == 'logout') {
                await _logoutToLoginScreen();
                return;
              }
              if (value == 'profile') {
                _openProfileDialog();
                return;
              }
              if (value == 'about') {
                _openAppAboutSheet();
                return;
              }
              if (value.startsWith('reciter:')) {
                final id = value.replaceFirst('reciter:', '');
                final r = quranReciters.firstWhere(
                  (x) => x.id == id,
                  orElse: () => quranReciters.first,
                );
                setState(() => _selectedReciter = r);
                if (activePost != null && _isAdvancingQueue) {
                  await _playCurrentQueuedAyah(activePost);
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                value: 'profile',
                child: Row(
                  children: [
                    const Icon(Icons.person_outline, size: 18, color: fbBlue),
                    const SizedBox(width: 8),
                    Text('بيانات الحساب: $_userFirstName $_userLastName'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'about',
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 18, color: fbBlue),
                    SizedBox(width: 8),
                    Text('عن التطبيق'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              for (final r in quranReciters)
                PopupMenuItem<String>(
                  value: 'reciter:${r.id}',
                  child: Text(r.nameAr),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 18, color: Colors.red),
                    SizedBox(width: 8),
                    Text(
                      'تسجيل الخروج',
                      style: TextStyle(color: Colors.red),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _buildTopNavTabs(),
          const Divider(height: 1, color: fbDivider),
          if (_showReminderBanner)
            Container(
              color: const Color(0xFFE7F3FF),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, size: 20, color: fbTextGrey),
                    onPressed: () =>
                        setState(() => _showReminderBanner = false),
                  ),
                  TextButton(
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
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: Color(0xFF0A3D8F),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.menu_book_rounded, color: fbBlue, size: 20),
                ],
              ),
            ),
          if (_showSearchBar)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: TextField(
                controller: _wordSearchCtrl,
                readOnly: true,
                onTap: _openSurahIndexAndSearch,
                decoration: InputDecoration(
                  hintText: 'ابحث باسم السورة أو افتح الفهرس...',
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
          if (hasActiveAudio)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  if (_isAudioLoading)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      _activeRadioTitle != null
                          ? Icons.radio_rounded
                          : Icons.volume_up,
                      color: fbBlue,
                    ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _activeRadioTitle ??
                          _activeStoryTitle ??
                          (activePost != null
                              ? '${activePost.surahName} • ص ${activePost.pageNumber} • آية $_activeAyahNumber'
                              : 'جاري التشغيل...'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_activePostId != null) ...[
                    IconButton(
                      tooltip: _autoFollowPages
                          ? 'إيقاف تتبع الصفحات تلقائياً'
                          : 'تفعيل تتبع الصفحات تلقائياً',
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
                  ],
                  TextButton(onPressed: _stopAudio, child: const Text('توقف')),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _feedScrollController,
              itemCount: _displayPosts.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _buildFacebookWhatIsOnYourMindRow();
                }

                if (index == 1) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: _buildStoriesRow(),
                  );
                }

                final post = _displayPosts[index - 2];
                final isPlaying = _activePostId == post.id;
                final isRead = _readPostIds.contains(post.id);

                void toggleRead() {
                  setState(() {
                    if (isRead) {
                      _readPostIds.remove(post.id);
                    } else {
                      _readPostIds.add(post.id);
                    }
                  });
                }

                return AnimatedContainer(
                  key: _keyForPost(post.id),
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.only(bottom: 10),
                  color: isRead ? readCardBg : Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: isRead ? readCardHeader : fbBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isRead ? readCardBorder : fbDivider,
                                ),
                              ),
                              child: Icon(
                                isRead
                                    ? Icons.check_circle_rounded
                                    : Icons.article_outlined,
                                color: isRead ? readCardBorder : fbBlue,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'صفحة ${post.pageNumber} • ${post.surahName}',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: isRead ? readCardText : fbTextDark,
                                    ),
                                  ),
                                  Text(
                                    'الجزء ${post.juzNumber} • ${post.revelationType} • آيات ${post.fromAyah}–${post.toAyah}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: isRead ? readCardBorder : fbTextGrey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'الاستماع للصفحة',
                              icon: Icon(
                                isPlaying ? Icons.stop_circle : Icons.headphones,
                                color: isPlaying ? fbBlue : fbTextGrey,
                              ),
                              onPressed: () => isPlaying
                                  ? _stopAudio()
                                  : _jumpToPostIndex(index - 2),
                            ),
                          ],
                        ),
                      ),
                      _buildMushafPageBody(post, isPlaying, isRead),
                      Divider(
                        height: 1,
                        color: isRead
                            ? readCardBorder.withValues(alpha: 0.35)
                            : fbDivider,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: toggleRead,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      isRead
                                          ? Icons.thumb_up_alt_rounded
                                          : Icons.thumb_up_off_alt_rounded,
                                      size: 20,
                                      color: isRead ? readCardBorder : fbTextGrey,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'قرئت',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: isRead
                                            ? readCardBorder
                                            : fbTextGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 24,
                            color: isRead
                                ? readCardBorder.withValues(alpha: 0.35)
                                : fbDivider,
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () => _showTafsir(post),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.menu_book_rounded,
                                      size: 20,
                                      color:
                                          isRead ? readCardText : fbTextGrey,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'تفسير',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color:
                                            isRead ? readCardText : fbTextGrey,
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
  final int? selectedSurahNumber;

  const _QuranIndexSheet({
    required this.surahIndex,
    required this.allPosts,
    required this.selectedSurahNumber,
  });

  @override
  State<_QuranIndexSheet> createState() => _QuranIndexSheetState();
}

class _QuranIndexSheetState extends State<_QuranIndexSheet> {
  static const fbBlue = Color(0xFF1877F2);
  static const fbBg = Color(0xFFF0F2F5);
  static const fbTextDark = Color(0xFF050505);
  static const fbDivider = Color(0xFFCED0D4);
  static const readCardBorder = Color(0xFF2E7D32);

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

  void _closeWithResult(int? value) {
    _focusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(value);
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

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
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
                    if (widget.selectedSurahNumber != null)
                      TextButton(
                        onPressed: () => _closeWithResult(-1),
                        child: const Text('الترتيب الأصلي'),
                      ),
                    IconButton(
                      onPressed: () => _closeWithResult(null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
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
              const SizedBox(height: 8),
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
                    return ListTile(
                      selected: selected,
                      selectedTileColor: const Color(0xFFE7F3FF),
                      leading: CircleAvatar(
                        backgroundColor:
                            selected ? fbBlue : const Color(0xFFE8F5E9),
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
                      onTap: () => _closeWithResult(entry.key),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoryAdhkarCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Color> colors;
  final IconData icon;
  final VoidCallback onTap;

  const _StoryAdhkarCard({
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.25),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Icon(icon, color: Colors.white, size: 19),
            ),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
            Text(
              subtitle,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
