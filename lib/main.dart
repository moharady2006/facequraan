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
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: const Color(0xFF050505).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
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
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'سجّل الدخول لمتابعة وردك وبياناتك',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 14.5),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    color: Colors.white,
                    elevation: 6,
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
                          const SizedBox(height: 6),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _rememberMe,
                            activeColor: fbBlue,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text(
                              'حفظ بيانات الدخول عند الفتح القادم',
                              style: TextStyle(fontSize: 13.5),
                            ),
                            onChanged: (v) =>
                                setState(() => _rememberMe = v ?? false),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: fbBlue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: _busy ? null : _loginWithForm,
                              child: const Text(
                                'تسجيل الدخول',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          if (_canUseBiometrics) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: fbBlue,
                                  side: const BorderSide(color: fbBlue),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: _busy ? null : _loginWithBiometrics,
                                icon: const Icon(Icons.fingerprint, size: 24),
                                label: const Text(
                                  'الدخول ببصمة الإصبع',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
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

String toEnglishNumbers(String input) {
  const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  const english = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  String str = input;
  for (int i = 0; i < arabic.length; i++) {
    str = str.replaceAll(arabic[i], english[i]);
  }
  return str;
}

String toArabicNumbers(dynamic input) {
  return toEnglishNumbers(input.toString());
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
    id: 'minshawi_mujawwad',
    nameAr: 'محمد صديق المنشاوي (مجود)',
    everyAyahFolder: 'Minshawy_Mujawwad_192kbps',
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
  QuranReciter(
    id: 'sudais',
    nameAr: 'عبد الرحمن السديس',
    everyAyahFolder: 'Abdurrahmaan_As-Sudais_192kbps',
  ),
  QuranReciter(
    id: 'abdul_basit_murattal',
    nameAr: 'عبد الباسط عبد الصمد (مرتل)',
    everyAyahFolder: 'Abdul_Basit_Murattal_128kbps',
  ),
  QuranReciter(
    id: 'abdul_basit_mujawwad',
    nameAr: 'عبد الباسط عبد الصمد (مجود)',
    everyAyahFolder: 'Abdul_Basit_Mujawwad_192kbps',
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

  Future<void> playUrl(String url) async {
    await player.stop();
    await player.play(UrlSource(url));
  }

  Future<void> stop() => player.stop();

  Future<void> dispose() => player.dispose();
}

class SavedAppState {
  final Set<String> readPosts;
  final Set<String> savedPosts;
  final Map<String, int> adhkarRemaining;
  final String firstName;
  final String middleName;
  final String lastName;
  final String email;
  final String birthDate;
  final Uint8List? profileImageBytes;
  final String? lastReadPostId;
  final double quranFontSize;
  final bool mushafPageStyle;
  final int dailyReadCount;
  final String dailyReadDate;
  final String reciterId;

  const SavedAppState({
    required this.readPosts,
    required this.savedPosts,
    required this.adhkarRemaining,
    required this.firstName,
    required this.middleName,
    required this.lastName,
    required this.email,
    required this.birthDate,
    required this.profileImageBytes,
    required this.lastReadPostId,
    required this.quranFontSize,
    required this.mushafPageStyle,
    required this.dailyReadCount,
    required this.dailyReadDate,
    required this.reciterId,
  });
}

class PrefsService {
  static const String _kSelectedReciterId = 'selected_reciter_id';
  static const String _kMushafPageStyle = 'mushaf_page_style';

  static String todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static void _seedAdhkarGroup(
    Map<String, int> target,
    SharedPreferences prefs,
    String prefix,
    List<DhikrItem> items,
  ) {
    for (int i = 0; i < items.length; i++) {
      final key = '${prefix}_$i';
      target[key] = prefs.getInt('adhkar_$key') ?? items[i].targetCount;
    }
  }

  static Future<SavedAppState> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final today = todayKey();

    final readPosts = (prefs.getStringList('read_posts') ?? const []).toSet();
    final savedPosts = (prefs.getStringList('saved_posts') ?? const []).toSet();

    final Map<String, int> adhkarRemaining = {};
    _seedAdhkarGroup(adhkarRemaining, prefs, 'morning', morningAdhkar);
    _seedAdhkarGroup(adhkarRemaining, prefs, 'evening', eveningAdhkar);
    _seedAdhkarGroup(adhkarRemaining, prefs, 'prayer', prayerAdhkar);
    _seedAdhkarGroup(adhkarRemaining, prefs, 'travel', travelAdhkar);
    _seedAdhkarGroup(adhkarRemaining, prefs, 'ride', rideAdhkar);
    _seedAdhkarGroup(adhkarRemaining, prefs, 'leave_home', leaveHomeAdhkar);
    _seedAdhkarGroup(adhkarRemaining, prefs, 'enter_home', enterHomeAdhkar);

    Uint8List? imageBytes;
    final b64 = prefs.getString('user_profile_image_b64');
    if (b64 != null && b64.isNotEmpty) {
      try {
        imageBytes = base64Decode(b64);
      } catch (_) {
        imageBytes = null;
      }
    }

    final savedDate = prefs.getString('daily_read_date') ?? today;
    final dailyReadCount = savedDate == today
        ? (prefs.getInt('daily_read_count') ?? 0)
        : 0;

    return SavedAppState(
      readPosts: readPosts,
      savedPosts: savedPosts,
      adhkarRemaining: adhkarRemaining,
      firstName: prefs.getString('user_first_name') ?? '',
      middleName: prefs.getString('user_middle_name') ?? '',
      lastName: prefs.getString('user_last_name') ?? '',
      email: prefs.getString('user_email') ?? '',
      birthDate: prefs.getString('user_birth_date') ?? '',
      profileImageBytes: imageBytes,
      lastReadPostId: prefs.getString('last_read_post_id'),
      quranFontSize: (prefs.getDouble('quran_font_size') ?? 24)
          .clamp(20.0, 34.0)
          .toDouble(),
      mushafPageStyle: prefs.getBool(_kMushafPageStyle) ?? true,
      dailyReadCount: dailyReadCount,
      dailyReadDate: today,
      reciterId: prefs.getString(_kSelectedReciterId) ?? quranReciters.first.id,
    );
  }

  static Future<void> savePosts(
    Set<String> readPosts,
    Set<String> savedPosts,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('read_posts', readPosts.toList());
    await prefs.setStringList('saved_posts', savedPosts.toList());
  }

  static Future<void> saveAdhkar(Map<String, int> adhkarRemaining) async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in adhkarRemaining.entries) {
      await prefs.setInt('adhkar_${entry.key}', entry.value);
    }
  }

  static Future<void> saveProfile({
    required String firstName,
    required String middleName,
    required String lastName,
    required String email,
    required String birthDate,
    Uint8List? imageBytes,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_first_name', firstName);
    await prefs.setString('user_middle_name', middleName);
    await prefs.setString('user_last_name', lastName);
    await prefs.setString('user_email', email);
    await prefs.setString('user_birth_date', birthDate);
    if (imageBytes != null) {
      await prefs.setString('user_profile_image_b64', base64Encode(imageBytes));
    } else {
      await prefs.remove('user_profile_image_b64');
    }
  }

  static String buildBackupJson({
    required String firstName,
    required String middleName,
    required String lastName,
    required String email,
    required String birthDate,
    required Set<String> readPosts,
    required Set<String> savedPosts,
    required Map<String, int> adhkarRemaining,
    required double quranFontSize,
    required bool mushafPageStyle,
    required int dailyReadCount,
    required String dailyReadDate,
    required String reciterId,
  }) {
    return jsonEncode({
      'app': 'facequran',
      'version': 1,
      'profile': {
        'firstName': firstName,
        'middleName': middleName,
        'lastName': lastName,
        'email': email,
        'birthDate': birthDate,
      },
      'readPosts': readPosts.toList(),
      'savedPosts': savedPosts.toList(),
      'adhkarRemaining': adhkarRemaining,
      'quranFontSize': quranFontSize,
      'mushafPageStyle': mushafPageStyle,
      'dailyReadCount': dailyReadCount,
      'dailyReadDate': dailyReadDate,
      'reciterId': reciterId,
    });
  }

  static Future<bool> restoreBackupJson(String rawJson) async {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return false;
      final profile =
          (decoded['profile'] as Map?)?.cast<String, dynamic>() ?? {};
      final readList = ((decoded['readPosts'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      final savedList = ((decoded['savedPosts'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      final adhkarMap = ((decoded['adhkarRemaining'] as Map?) ?? const {});
      final double fontSize =
          ((decoded['quranFontSize'] as num?)?.toDouble() ?? 24)
              .clamp(20.0, 34.0)
              .toDouble();
      final bool mushafPageStyle =
          decoded['mushafPageStyle'] is bool ? decoded['mushafPageStyle'] : true;
      final dailyCount = (decoded['dailyReadCount'] as num?)?.toInt() ?? 0;
      final dailyDate = decoded['dailyReadDate']?.toString() ?? todayKey();
      final reciterId =
          decoded['reciterId']?.toString() ?? quranReciters.first.id;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'user_first_name',
        profile['firstName']?.toString() ?? '',
      );
      await prefs.setString(
        'user_middle_name',
        profile['middleName']?.toString() ?? '',
      );
      await prefs.setString(
        'user_last_name',
        profile['lastName']?.toString() ?? '',
      );
      await prefs.setString(
        'user_email',
        profile['email']?.toString() ?? '',
      );
      await prefs.setString(
        'user_birth_date',
        profile['birthDate']?.toString() ?? '',
      );
      await prefs.setStringList('read_posts', readList);
      await prefs.setStringList('saved_posts', savedList);
      for (final entry in adhkarMap.entries) {
        final v = int.tryParse(entry.value.toString());
        if (v != null) {
          await prefs.setInt('adhkar_${entry.key}', v);
        }
      }
      await prefs.setDouble('quran_font_size', fontSize);
      await prefs.setBool(_kMushafPageStyle, mushafPageStyle);
      await prefs.setInt('daily_read_count', dailyCount);
      await prefs.setString('daily_read_date', dailyDate);
      await prefs.setString(_kSelectedReciterId, reciterId);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> saveLastReadPostId(String? postId) async {
    final prefs = await SharedPreferences.getInstance();
    if (postId == null) {
      await prefs.remove('last_read_post_id');
    } else {
      await prefs.setString('last_read_post_id', postId);
    }
  }

  static Future<void> saveFontSize(double size) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('quran_font_size', size.clamp(20.0, 34.0).toDouble());
  }

  static Future<void> saveMushafPageStyle(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kMushafPageStyle, enabled);
  }

  static Future<void> saveDailyRead(int count, String date) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('daily_read_count', count);
    await prefs.setString('daily_read_date', date);
  }

  static Future<void> saveReciterId(String reciterId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSelectedReciterId, reciterId);
  }

  static Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where(
          (k) =>
              k == 'read_posts' ||
              k == 'saved_posts' ||
              k.startsWith('user_') ||
              k.startsWith('adhkar_') ||
              k == 'last_read_post_id' ||
              k == 'quran_font_size' ||
              k == _kMushafPageStyle ||
              k == 'daily_read_count' ||
              k == 'daily_read_date',
        )
        .toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }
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
  final Set<int> juzNumbers;
  final int pageNumber;
  final int fromAyah;
  final int toAyah;
  final List<QuranAyahItem> ayahs;
  final String ayahsText;
  final String normalizedSearchText;
  final bool isFullSurah;
  final bool startsWithSurahHeader;

  QuranPost({
    required this.id,
    required this.surahNumber,
    required this.surahName,
    required this.revelationType,
    required this.juzNumber,
    required this.juzNumbers,
    required this.pageNumber,
    required this.fromAyah,
    required this.toAyah,
    required this.ayahs,
    required this.ayahsText,
    required this.normalizedSearchText,
    required this.isFullSurah,
    required this.startsWithSurahHeader,
  });
}

class QuranFeedPage extends StatefulWidget {
  const QuranFeedPage({super.key});

  static final ValueNotifier<int> openNextUnreadTick = ValueNotifier<int>(0);

  static void requestOpenNextUnreadPost() {
    openNextUnreadTick.value++;
  }

  @override
  State<QuranFeedPage> createState() => _QuranFeedPageState();
}

class _QuranFeedPageState extends State<QuranFeedPage> {
  final ScrollController _feedScrollController = ScrollController();
  final QuranAudioController _audio = QuranAudioController();
  final Map<String, GlobalKey> _postItemKeys = {};
  final GlobalKey _bellTabKey = GlobalKey();
  final FocusNode _wordSearchFocusNode = FocusNode();

  List<QuranPost> _allPosts = [];
  List<QuranPost> _filteredPosts = [];
  List<MapEntry<int, String>> _surahIndex = const [];
  final Set<String> _readPosts = {};
  final Set<String> _savedPosts = {};
  final Map<int, List<dynamic>> _tafsirCache = {};
  bool _isLoading = true;
  bool _showSearchBar = false;
  bool _dailyReminderDismissed = false;
  bool _pendingOpenNextUnread = false;
  String? _loadError;
  int _selectedTab = 0;
  int _selectedFilter = 0;
  int? _selectedJuz;
  int? _selectedSurahNumber;
  double _quranFontSize = 24;
  bool _mushafPageStyle = true;
  String? _lastReadPostId;
  int _dailyReadCount = 0;
  String _dailyReadDate = PrefsService.todayKey();

  final TextEditingController _surahSearchController = TextEditingController();
  final TextEditingController _wordSearchController = TextEditingController();
  final TextEditingController _ayahNumberController = TextEditingController();

  QuranReciter _selectedReciter = quranReciters.first;
  String? _activePostAudioId;
  int? _activePostIndex;
  int? _activeSurahNumber;
  int? _activeAyahNumber;
  int _queueIndexInPost = 0;
  int _queueEndAyah = 0;
  bool _isAudioLoading = false;
  bool _isAdvancingQueue = false;

  bool _autoFollowActivePost = true;
  DateTime? _lastManualScrollAt;
  String? _lastAutoScrolledPostId;

  final Map<String, int> _adhkarRemaining = {};
  final Set<String> _completionShownGroups = {};

  String _firstName = '';
  String _middleName = '';
  String _lastName = '';
  String _email = '';
  String _birthDate = '';
  Uint8List? _profileImageBytes;

  static const String quranAssetPath = 'lib/assets/quran_uthmani.json';
  static const Color fbBlue = Color(0xFF1877F2);
  static const Color fbBg = Color(0xFFF0F2F5);
  static const Color fbIconBg = Color(0xFFE4E6EB);
  static const Color fbTextDark = Color(0xFF050505);
  static const Color fbTextGrey = Color(0xFF65676B);
  static const Color fbDivider = Color(0xFFCED0D4);

  static const Color readCardBg = Color(0xFFE8F5E9);
  static const Color readCardBorder = Color(0xFF2E7D32);
  static const Color readVerseBg = Color(0xFFD7EEDB);

  @override
  void initState() {
    super.initState();
    QuranFeedPage.openNextUnreadTick.addListener(_handleExternalUnreadOpen);
    _audio.player.onPlayerComplete.listen((_) async {
      await _playNextInPostQueue();
    });
    _initAdhkarCounters();
    _initializeApp();
  }

  GlobalKey _keyForPost(String postId) {
    return _postItemKeys.putIfAbsent(postId, () => GlobalKey());
  }

  void _openSurahIndexAndSearch() {
    setState(() => _showSearchBar = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_feedScrollController.hasClients) {
        _feedScrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
      _wordSearchFocusNode.requestFocus();
    });
  }

  void _scheduleAutoScrollToPost(String postId, {bool force = false}) {
    if (!_autoFollowActivePost || !mounted) return;
    if (!force && _lastAutoScrolledPostId == postId) return;

    if (!force &&
        _lastManualScrollAt != null &&
        DateTime.now().difference(_lastManualScrollAt!) <
            const Duration(seconds: 4)) {
      return;
    }

    _lastAutoScrolledPostId = postId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_autoFollowActivePost || _activePostAudioId == null) {
        return;
      }
      final ctx = _postItemKeys[postId]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        alignment: 0.14,
      );
    });
  }

  void _handleExternalUnreadOpen() {
    _pendingOpenNextUnread = true;
    if (!_isLoading && _allPosts.isNotEmpty) {
      _consumePendingUnreadOpen();
    }
  }

  void _consumePendingUnreadOpen() {
    if (!_pendingOpenNextUnread || _allPosts.isEmpty) return;
    _pendingOpenNextUnread = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openDailyFiveAyahPost();
    });
  }

  Future<void> _initializeApp() async {
    final saved = await PrefsService.loadAll();
    if (!mounted) return;
    final matchedReciter = quranReciters.firstWhere(
      (r) => r.id == saved.reciterId,
      orElse: () => quranReciters.first,
    );
    setState(() {
      _readPosts
        ..clear()
        ..addAll(saved.readPosts);
      _savedPosts
        ..clear()
        ..addAll(saved.savedPosts);
      _adhkarRemaining
        ..clear()
        ..addAll(saved.adhkarRemaining);
      _firstName = saved.firstName;
      _middleName = saved.middleName;
      _lastName = saved.lastName;
      _email = saved.email;
      _birthDate = saved.birthDate;
      _profileImageBytes = saved.profileImageBytes;
      _lastReadPostId = saved.lastReadPostId;
      _quranFontSize = saved.quranFontSize;
      _mushafPageStyle = saved.mushafPageStyle;
      _dailyReadCount = saved.dailyReadCount;
      _dailyReadDate = saved.dailyReadDate;
      _selectedReciter = matchedReciter;
    });
    await _fetchQuran();
  }

  Future<void> _togglePostStyle() async {
    final next = !_mushafPageStyle;
    setState(() => _mushafPageStyle = next);
    await PrefsService.saveMushafPageStyle(next);
  }

  @override
  void dispose() {
    QuranFeedPage.openNextUnreadTick.removeListener(_handleExternalUnreadOpen);
    _wordSearchFocusNode.dispose();
    _surahSearchController.dispose();
    _wordSearchController.dispose();
    _ayahNumberController.dispose();
    _feedScrollController.dispose();
    _audio.dispose();
    super.dispose();
  }

  bool get _shouldShowDailyFiveAyahReminder {
    final today = PrefsService.todayKey();
    final readToday = _dailyReadDate == today ? _dailyReadCount : 0;
    return !_dailyReminderDismissed && readToday == 0 && _allPosts.isNotEmpty;
  }

  QuranPost? _nextUnreadFiveAyahPost() {
    for (final post in _allPosts) {
      if (!_readPosts.contains(post.id)) {
        return post;
      }
    }
    return _allPosts.isNotEmpty ? _allPosts.first : null;
  }

  void _openDailyFiveAyahPost() {
    final target = _nextUnreadFiveAyahPost();
    if (target == null) return;
    _resetFilters();
    final idx = _filteredPosts.indexWhere((p) => p.id == target.id);
    if (idx != -1 && _feedScrollController.hasClients) {
      final approxOffset = (idx * 390).toDouble();
      _feedScrollController.animateTo(
        approxOffset,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    }
  }

  int _completedSurahsCount() {
    if (_allPosts.isEmpty) return 0;

    final Map<int, List<QuranPost>> postsBySurah = {};
    for (final post in _allPosts) {
      postsBySurah.putIfAbsent(post.surahNumber, () => []).add(post);
    }

    int completed = 0;
    for (final entry in postsBySurah.entries) {
      final surahPosts = entry.value;
      if (surahPosts.isNotEmpty &&
          surahPosts.every((p) => _readPosts.contains(p.id))) {
        completed++;
      }
    }

    return completed.clamp(0, 114);
  }

  List<MapEntry<QuranPost, int>> _readSurahsSummary() {
    if (_allPosts.isEmpty) return const [];

    final Map<int, List<QuranPost>> postsBySurah = {};
    for (final post in _allPosts) {
      postsBySurah.putIfAbsent(post.surahNumber, () => []).add(post);
    }

    final List<MapEntry<QuranPost, int>> result = [];
    for (final entry in postsBySurah.entries) {
      final surahPosts = entry.value;
      final readPages =
          surahPosts.where((p) => _readPosts.contains(p.id)).length;
      if (readPages > 0) {
        result.add(MapEntry(surahPosts.first, readPages));
      }
    }
    return result;
  }

  void _showSavedAppInfoSheet() {
    final today = PrefsService.todayKey();
    final effectiveDailyCount = _dailyReadDate == today ? _dailyReadCount : 0;
    final completedSurahs = _completedSurahsCount();
    final totalAdhkarRemaining = _adhkarRemaining.values.fold<int>(
      0,
      (sum, v) => sum + v,
    );
    final fullName = [_firstName, _middleName, _lastName]
        .where((s) => s.trim().isNotEmpty)
        .join(' ');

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
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: fbTextDark),
                    ),
                    const Spacer(),
                    const Text(
                      'معلومات التطبيق المحفوظة',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.bold,
                        color: fbTextDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    _buildPostMushafAvatar(size: 38),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(color: fbDivider, height: 1),
                const SizedBox(height: 12),
                _infoRow('التطبيق', 'facequran'),
                _infoRow(
                  'المستخدم',
                  fullName.isEmpty ? 'غير مسجل بعد' : fullName,
                ),
                _infoRow(
                  'البريد المحفوظ',
                  _email.trim().isEmpty ? 'غير مسجل' : _email.trim(),
                ),
                _infoRow(
                  'السور المكتملة',
                  '$completedSurahs / 114',
                ),
                _infoRow(
                  'الصفحات المقروءة',
                  '${_readPosts.length}',
                ),
                _infoRow(
                  'الصفحات المحفوظة',
                  '${_savedPosts.length}',
                ),
                _infoRow(
                  'ورد اليوم',
                  '$effectiveDailyCount',
                ),
                _infoRow(
                  'القارئ المختار',
                  _selectedReciter.nameAr,
                ),
                _infoRow(
                  'حجم خط المصحف',
                  '${_quranFontSize.round()}',
                ),
                _infoRow(
                  'متبقي عدّادات الأذكار',
                  '$totalAdhkarRemaining',
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: fbBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _currentBackupJson()),
                          );
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم نسخ بيانات التطبيق المحفوظة'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 19),
                        label: const Text(
                          'نسخ البيانات',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: fbTextDark,
                          side: const BorderSide(color: fbDivider),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const AboutAppPage(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.info_outline, size: 19),
                        label: const Text(
                          'صفحة عن التطبيق',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.start,
              style: const TextStyle(
                color: fbTextDark,
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '$label:',
            style: const TextStyle(
              color: fbTextGrey,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryPill({
    required String title,
    required String value,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: const TextStyle(
              color: fbTextGrey,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showBellDropdownMenu() async {
    final completedSurahs = _completedSurahsCount();
    final readPagesCount = _readPosts.length;
    final summary = _readSurahsSummary();

    final renderBox =
        _bellTabKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;

    RelativeRect position = const RelativeRect.fromLTRB(24, 120, 24, 0);
    if (renderBox != null && overlay != null) {
      final topLeft = renderBox.localToGlobal(Offset.zero, ancestor: overlay);
      final bottomRight = renderBox.localToGlobal(
        renderBox.size.bottomRight(Offset.zero),
        ancestor: overlay,
      );
      position = RelativeRect.fromLTRB(
        topLeft.dx,
        bottomRight.dy + 4,
        overlay.size.width - bottomRight.dx,
        0,
      );
    }

    final selectedSurah = await showMenu<int>(
      context: context,
      position: position,
      color: Colors.white,
      elevation: 10,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      constraints: const BoxConstraints(
        minWidth: 290,
        maxWidth: 360,
        maxHeight: 420,
      ),
      items: [
        PopupMenuItem<int>(
          enabled: false,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ملخص القراءة',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: fbTextDark,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _summaryPill(
                        title: 'السور المكتملة',
                        value: '$completedSurahs / 114',
                        color: readCardBorder,
                        bg: readCardBg,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _summaryPill(
                        title: 'الصفحات المقروءة',
                        value: '$readPagesCount',
                        color: fbBlue,
                        bg: const Color(0xFFE7F3FF),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Divider(height: 1, color: fbDivider),
              ],
            ),
          ),
        ),
        if (summary.isEmpty)
          const PopupMenuItem<int>(
            enabled: false,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Text(
                'لم يتم تسجيل قراءة أي سورة بعد.',
                style: TextStyle(color: fbTextGrey, fontSize: 13.5),
              ),
            ),
          )
        else
          ...summary.map((entry) {
            final surahFirstPost = entry.key;
            final readPages = entry.value;
            final totalPages = _allPosts
                .where((p) => p.surahNumber == surahFirstPost.surahNumber)
                .length;
            final isFullRead = readPages == totalPages;

            return PopupMenuItem<int>(
              value: surahFirstPost.surahNumber,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Row(
                  children: [
                    Icon(
                      isFullRead ? Icons.check_circle : Icons.menu_book_rounded,
                      color: isFullRead ? readCardBorder : fbBlue,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        surahFirstPost.surahName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: fbTextDark,
                        ),
                      ),
                    ),
                    Text(
                      isFullRead ? 'مكتملة' : '$readPages/$totalPages',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isFullRead ? readCardBorder : fbTextGrey,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );

    if (selectedSurah != null && mounted) {
      _selectSurahFromIndex(selectedSurah);
      setState(() {
        _selectedTab = 0;
        _showSearchBar = true;
      });
    }
  }

  Widget _withHoverTooltip({required String message, required Widget child}) {
    return Tooltip(
      message: message,
      waitDuration: const Duration(milliseconds: 200),
      showDuration: const Duration(seconds: 2),
      child: MouseRegion(cursor: SystemMouseCursors.click, child: child),
    );
  }

  void _seedLocalAdhkarGroup(String prefix, List<DhikrItem> items) {
    for (int i = 0; i < items.length; i++) {
      _adhkarRemaining.putIfAbsent('${prefix}_$i', () => items[i].targetCount);
    }
  }

  void _initAdhkarCounters() {
    _seedLocalAdhkarGroup('morning', morningAdhkar);
    _seedLocalAdhkarGroup('evening', eveningAdhkar);
    _seedLocalAdhkarGroup('prayer', prayerAdhkar);
    _seedLocalAdhkarGroup('travel', travelAdhkar);
    _seedLocalAdhkarGroup('ride', rideAdhkar);
    _seedLocalAdhkarGroup('leave_home', leaveHomeAdhkar);
    _seedLocalAdhkarGroup('enter_home', enterHomeAdhkar);
  }

  void _openAdhkarPickerSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    'اختر مجموعة الأذكار',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: fbTextDark,
                    ),
                  ),
                ),
                const Divider(color: fbDivider),
                ListTile(
                  leading: const Icon(
                    Icons.wb_sunny_rounded,
                    color: Color(0xFF1565C0),
                  ),
                  title: const Text(
                    'أذكار الصباح',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('تُقال من الفجر حتى شروق الشمس'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdhkarStory(
                      prefix: 'morning',
                      storyTitle: 'أذكار الصباح',
                      subtitle: 'تُقال من الفجر حتى شروق الشمس',
                      items: morningAdhkar,
                      accentColor: const Color(0xFF1565C0),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.nights_stay_rounded,
                    color: Color(0xFF1B5E20),
                  ),
                  title: const Text(
                    'أذكار المساء',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('تُقال من العصر حتى منتصف الليل'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdhkarStory(
                      prefix: 'evening',
                      storyTitle: 'أذكار المساء',
                      subtitle: 'تُقال من العصر حتى منتصف الليل',
                      items: eveningAdhkar,
                      accentColor: const Color(0xFF1B5E20),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.mosque_rounded, color: fbBlue),
                  title: const Text(
                    'أذكار الصلاة',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('الأذكار المشروعة دبر الصلوات المكتوبة'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdhkarStory(
                      prefix: 'prayer',
                      storyTitle: 'أذكار الصلاة',
                      subtitle: 'الأذكار المشروعة دبر الصلوات المكتوبة',
                      items: prayerAdhkar,
                      accentColor: fbBlue,
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.flight_takeoff_rounded,
                    color: Color(0xFF6A1B9A),
                  ),
                  title: const Text(
                    'أذكار السفر',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('دعاء السفر والبر والتقوى'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdhkarStory(
                      prefix: 'travel',
                      storyTitle: 'أذكار السفر',
                      subtitle: 'دعاء السفر والبر والتقوى',
                      items: travelAdhkar,
                      accentColor: const Color(0xFF6A1B9A),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.directions_car_rounded,
                    color: Color(0xFF00695C),
                  ),
                  title: const Text(
                    'أذكار ركوب الدابة',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('ذكر الركوب والتسبيح والتكبير'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdhkarStory(
                      prefix: 'ride',
                      storyTitle: 'أذكار ركوب الدابة',
                      subtitle: 'ذكر الركوب والتسبيح والتكبير',
                      items: rideAdhkar,
                      accentColor: const Color(0xFF00695C),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFEF6C00),
                  ),
                  title: const Text(
                    'أذكار الخروج من المنزل',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('التوكل والاستعاذة عند مغادرة البيت'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdhkarStory(
                      prefix: 'leave_home',
                      storyTitle: 'أذكار الخروج من المنزل',
                      subtitle: 'التوكل والاستعاذة عند مغادرة البيت',
                      items: leaveHomeAdhkar,
                      accentColor: const Color(0xFFEF6C00),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.login_rounded,
                    color: Color(0xFF2E7D32),
                  ),
                  title: const Text(
                    'أذكار دخول المنزل',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('البسملة والتوكل والسلام على الأهل'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAdhkarStory(
                      prefix: 'enter_home',
                      storyTitle: 'أذكار دخول المنزل',
                      subtitle: 'البسملة والتوكل والسلام على الأهل',
                      items: enterHomeAdhkar,
                      accentColor: const Color(0xFF2E7D32),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _stopAudio() async {
    _isAdvancingQueue = false;
    _lastAutoScrolledPostId = null;
    await _audio.stop();
    if (!mounted) return;
    setState(() {
      _activePostAudioId = null;
      _activePostIndex = null;
      _activeSurahNumber = null;
      _activeAyahNumber = null;
      _queueIndexInPost = 0;
      _queueEndAyah = 0;
      _isAudioLoading = false;
    });
  }

  Future<void> _playPostRangeAudio(QuranPost post) async {
    if (_activePostAudioId == post.id) {
      await _stopAudio();
      return;
    }

    final postIndex = _allPosts.indexWhere((p) => p.id == post.id);
    if (postIndex == -1) return;

    await _jumpToPostIndex(postIndex);
  }

  Future<void> _jumpToPostIndex(int targetIndex) async {
    if (targetIndex < 0 || targetIndex >= _allPosts.length) return;
    final targetPost = _allPosts[targetIndex];
    if (targetPost.ayahs.isEmpty) return;

    _isAdvancingQueue = true;
    setState(() {
      _activePostAudioId = targetPost.id;
      _activePostIndex = targetIndex;
      _activeSurahNumber = targetPost.surahNumber;
      _queueIndexInPost = 0;
      _activeAyahNumber = targetPost.ayahs.first.numberInSurah;
      _queueEndAyah = targetPost.ayahs.last.numberInSurah;
      _isAudioLoading = true;
    });
    _scheduleAutoScrollToPost(targetPost.id, force: true);
    await _playCurrentQueuedAyah(targetPost.surahNumber);
  }

  Future<void> _playPreviousPost() async {
    final idx = _activePostIndex;
    if (idx == null || idx <= 0) return;
    await _jumpToPostIndex(idx - 1);
  }

  Future<void> _playNextPost() async {
    final idx = _activePostIndex;
    if (idx == null || idx >= _allPosts.length - 1) return;
    await _jumpToPostIndex(idx + 1);
  }

  List<QuranReciter> _buildFallbackReciters() {
    final ordered = <QuranReciter>[_selectedReciter];
    const preferredFallbackIds = [
      'alafasy',
      'minshawi_murattal',
      'husary',
    ];

    for (final id in preferredFallbackIds) {
      final reciter = quranReciters.firstWhere(
        (r) => r.id == id,
        orElse: () => quranReciters.first,
      );
      if (!ordered.any((r) => r.id == reciter.id)) {
        ordered.add(reciter);
      }
    }
    return ordered;
  }

  Future<void> _playCurrentQueuedAyah(int surahNumber) async {
    if (!_isAdvancingQueue) return;
    final currentAyah = _activeAyahNumber;
    if (currentAyah == null) {
      await _stopAudio();
      return;
    }

    final candidates = _buildFallbackReciters();

    for (int i = 0; i < candidates.length; i++) {
      if (!_isAdvancingQueue) return;
      final reciter = candidates[i];
      try {
        final url = _audio.ayahUrl(
          reciter: reciter,
          surahNumber: surahNumber,
          ayahNumber: currentAyah,
        );
        await _audio.playUrl(url);
        if (!mounted || !_isAdvancingQueue) return;
        setState(() => _isAudioLoading = false);

        if (i > 0) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  'تعذر ملف القارئ المختار؛ تم التشغيل بصوت ${reciter.nameAr}.',
                ),
                duration: const Duration(seconds: 3),
              ),
            );
        }
        return;
      } catch (_) {
        // جرّب القارئ الاحتياطي التالي
      }
    }

    await _stopAudio();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('تعذر تشغيل التلاوة، تحقق من الاتصال أو غيّر القارئ.'),
        ),
      );
  }

  Future<void> _playNextInPostQueue() async {
    if (!_isAdvancingQueue) return;
    final currentIndex = _activePostIndex;
    if (currentIndex == null ||
        currentIndex < 0 ||
        currentIndex >= _allPosts.length) {
      await _stopAudio();
      return;
    }

    final currentPost = _allPosts[currentIndex];
    final nextQueueIndex = _queueIndexInPost + 1;

    if (nextQueueIndex < currentPost.ayahs.length) {
      if (!mounted || !_isAdvancingQueue) return;
      setState(() {
        _queueIndexInPost = nextQueueIndex;
        _activeAyahNumber = currentPost.ayahs[nextQueueIndex].numberInSurah;
        _isAudioLoading = true;
      });
      await _playCurrentQueuedAyah(currentPost.surahNumber);
      return;
    }

    final nextPostIndex = currentIndex + 1;
    if (nextPostIndex >= _allPosts.length) {
      await _stopAudio();
      return;
    }

    await _jumpToPostIndex(nextPostIndex);
  }

  Future<void> _resetAllLocalData() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red, size: 26),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تأكيد إعادة الضبط',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
              ),
            ],
          ),
          content: const Text(
            'سيتم حذف الصفحات المقروءة والمحفوظة وعدّادات الأذكار والورد اليومي وبيانات الحساب نهائياً.',
            style: TextStyle(fontSize: 14.5, height: 1.7, color: fbTextDark),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('مسح الكل'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    await _stopAudio();
    await PrefsService.resetAll();
    if (!mounted) return;
    setState(() {
      _readPosts.clear();
      _savedPosts.clear();
      _adhkarRemaining.clear();
      _completionShownGroups.clear();
      _firstName = '';
      _middleName = '';
      _lastName = '';
      _email = '';
      _birthDate = '';
      _profileImageBytes = null;
      _lastReadPostId = null;
      _quranFontSize = 24;
      _mushafPageStyle = true;
      _dailyReadCount = 0;
      _dailyReadDate = PrefsService.todayKey();
      _selectedTab = 0;
      _selectedFilter = 0;
      _selectedJuz = null;
      _selectedSurahNumber = null;
    });
    _initAdhkarCounters();
    _applyFilters();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تمت إعادة ضبط جميع البيانات المحفوظة.')),
    );
  }

  void _resetFilters() {
    setState(() {
      _selectedTab = 0;
      _selectedFilter = 0;
      _selectedJuz = null;
      _selectedSurahNumber = null;
      _surahSearchController.clear();
      _wordSearchController.clear();
      _ayahNumberController.clear();
    });
    _applyFilters();
  }

  void _selectSurahFromIndex(int? surahNumber) {
    setState(() {
      _selectedSurahNumber = surahNumber;
      _surahSearchController.clear();
      _selectedFilter = 0;
    });
    _applyFilters();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_feedScrollController.hasClients) return;
      _feedScrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  void _resetAdhkarGroup(String prefix, List<DhikrItem> items) {
    setState(() {
      for (int i = 0; i < items.length; i++) {
        _adhkarRemaining['${prefix}_$i'] = items[i].targetCount;
      }
      _completionShownGroups.remove(prefix);
    });
    PrefsService.saveAdhkar(_adhkarRemaining);
  }

  void _showCompletionDialog(String title) {
    showDialog(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.verified, color: readCardBorder, size: 28),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ما شاء الله لقد أكملت القراءة',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: readCardBorder,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'تقبل الله منك قراءة $title وجعلها في ميزان حسناتك.',
            style: const TextStyle(
              fontSize: 15,
              height: 1.7,
              color: fbTextDark,
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: readCardBorder,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('الحمد لله'),
            ),
          ],
        ),
      ),
    );
  }

  void _showKhatmQuranDuaDialog() {
    showDialog(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.menu_book_rounded, color: fbBlue, size: 26),
              SizedBox(width: 8),
              Text(
                'دعاء ختم القرآن',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: fbBlue,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          content: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  khatmQuranDua,
                  style: TextStyle(
                    fontSize: 16.5,
                    height: 1.9,
                    color: fbTextDark,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  'تنبيه: دعاء ختم القرآن مشروع من الأدعية العامة وليس نصاً محدداً ملزماً في السنة.',
                  style: TextStyle(fontSize: 12, color: fbTextGrey),
                ),
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  const ClipboardData(text: khatmQuranDua),
                );
                if (!mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('تم نسخ الدعاء')));
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('نسخ'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: fbBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('آمين'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostMushafAvatar({double size = 40}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: readCardBorder.withValues(alpha: 0.45)),
      ),
      child: Icon(
        Icons.menu_book_rounded,
        color: readCardBorder,
        size: size * 0.56,
      ),
    );
  }

  void _openAdhkarStory({
    required String prefix,
    required String storyTitle,
    required String subtitle,
    required List<DhikrItem> items,
    required Color accentColor,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final int completedCount = List.generate(items.length, (i) {
              final rem =
                  _adhkarRemaining['${prefix}_$i'] ?? items[i].targetCount;
              return rem == 0 ? 1 : 0;
            }).fold(0, (a, b) => a + b);

            final bool isGroupCompleted = completedCount == items.length;
            final double bottomInset = MediaQuery.of(
              context,
            ).viewPadding.bottom;

            return Directionality(
              textDirection: TextDirection.rtl,
              child: SafeArea(
                top: false,
                child: Container(
                  height: MediaQuery.of(context).size.height * 0.82,
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_stories, color: accentColor),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$storyTitle ($completedCount/${items.length})',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: accentColor,
                              ),
                            ),
                          ),
                          _withHoverTooltip(
                            message: 'إعادة ضبط العدادات',
                            child: IconButton(
                              onPressed: () {
                                _resetAdhkarGroup(prefix, items);
                                setModalState(() {});
                              },
                              icon: const Icon(Icons.refresh),
                            ),
                          ),
                          _withHoverTooltip(
                            message: 'إغلاق',
                            child: IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                        ],
                      ),
                      const Divider(color: fbDivider),
                      Expanded(
                        child: ListView.separated(
                          itemCount: items.length + (isGroupCompleted ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            if (index == items.length && isGroupCompleted) {
                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: readCardBg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: readCardBorder,
                                    width: 1.8,
                                  ),
                                ),
                                child: const Text(
                                  'ما شاء الله لقد أكملت القراءة',
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.bold,
                                    color: readCardBorder,
                                  ),
                                ),
                              );
                            }
                            final item = items[index];
                            final key = '${prefix}_$index';
                            final int remaining =
                                _adhkarRemaining[key] ?? item.targetCount;
                            final bool isDone = remaining == 0;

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
                                      : accentColor.withValues(alpha: 0.35),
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
                                          : accentColor,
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
                                                _adhkarRemaining[key] =
                                                    remaining - 1;
                                              });
                                              PrefsService.saveAdhkar(
                                                _adhkarRemaining,
                                              );
                                              setModalState(() {});
                                              final nowDone = List.generate(
                                                items.length,
                                                (i) =>
                                                    (_adhkarRemaining['${prefix}_$i'] ??
                                                            items[i]
                                                                .targetCount) ==
                                                        0
                                                    ? 1
                                                    : 0,
                                              ).fold(0, (a, b) => a + b);
                                              if (nowDone == items.length &&
                                                  !_completionShownGroups
                                                      .contains(prefix)) {
                                                _completionShownGroups.add(
                                                  prefix,
                                                );
                                                Future.microtask(
                                                  () => _showCompletionDialog(
                                                    storyTitle,
                                                  ),
                                                );
                                              }
                                            },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: isDone
                                            ? readCardBorder
                                            : accentColor,
                                        foregroundColor: Colors.white,
                                      ),
                                      child: Text(
                                        isDone
                                            ? 'اكتمل (0)'
                                            : 'عداد القراءة: $remaining',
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
            );
          },
        );
      },
    );
  }

  void _openQuickSettingsSheet() {
    final today = PrefsService.todayKey();
    final effectiveDailyCount = _dailyReadDate == today ? _dailyReadCount : 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      'إعدادات القراءة والتلاوة',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: fbBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'ورد اليوم: $effectiveDailyCount',
                        style: const TextStyle(
                          color: fbBlue,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _selectedJuz,
                  decoration: const InputDecoration(
                    labelText: 'الجزء',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('كل الأجزاء'),
                    ),
                    ...List.generate(
                      30,
                      (i) => DropdownMenuItem<int?>(
                        value: i + 1,
                        child: Text('الجزء ${i + 1}'),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _selectedJuz = val;
                      _selectedFilter = 0;
                    });
                    setSheetState(() {});
                    _applyFilters();
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<QuranReciter>(
                  initialValue: _selectedReciter,
                  decoration: const InputDecoration(
                    labelText: 'القارئ',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: quranReciters
                      .map(
                        (r) =>
                            DropdownMenuItem(value: r, child: Text(r.nameAr)),
                      )
                      .toList(),
                  onChanged: (reciter) async {
                    if (reciter == null) return;
                    await _stopAudio();
                    await PrefsService.saveReciterId(reciter.id);
                    if (!mounted) return;
                    setState(() => _selectedReciter = reciter);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: const Color(0xFF8C7A4B),
                  title: const Text(
                    'نمط صفحة مصحف المدينة',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: Text(
                    _mushafPageStyle
                        ? 'إطار مصحف مزدوج وأرقام دائرية'
                        : 'الشكل الكلاسيكي للبوست',
                  ),
                  value: _mushafPageStyle,
                  onChanged: (val) async {
                    setState(() => _mushafPageStyle = val);
                    setSheetState(() {});
                    await PrefsService.saveMushafPageStyle(val);
                  },
                ),
                Row(
                  children: [
                    const Icon(Icons.format_size, size: 18, color: fbTextGrey),
                    const SizedBox(width: 6),
                    Text('حجم الخط: ${_quranFontSize.round()}'),
                    Expanded(
                      child: Slider(
                        value: _quranFontSize,
                        min: 20,
                        max: 34,
                        divisions: 14,
                        activeColor: fbBlue,
                        onChanged: (val) {
                          setState(() => _quranFontSize = val);
                          setSheetState(() {});
                        },
                        onChangeEnd: (val) => PrefsService.saveFontSize(val),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    if (_lastReadPostId != null)
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _jumpToLastReadPost();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: readCardBorder,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('استئناف القراءة'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _showKhatmQuranDuaDialog();
                      },
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: const Text('دعاء ختم القرآن'),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool('auth_session_active_v1', false);
                        if (!mounted) return;
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const Directionality(
                              textDirection: TextDirection.rtl,
                              child: AuthEntryGate(),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.logout, color: fbBlue),
                      label: const Text(
                        'تسجيل الخروج',
                        style: TextStyle(color: fbBlue),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _resetAllLocalData();
                      },
                      icon: const Icon(
                        Icons.delete_forever_outlined,
                        color: Colors.red,
                      ),
                      label: const Text(
                        'إعادة ضبط الكل',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFacebookTopHeader(double topInset) {
    final int completedSurahs = _completedSurahsCount();

    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(12, topInset + 6, 12, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 46,
            child: Row(
              children: [
                const Text(
                  'facequran',
                  style: TextStyle(
                    color: fbBlue,
                    fontWeight: FontWeight.w900,
                    fontSize: 28,
                    letterSpacing: -0.8,
                  ),
                ),
                const Spacer(),
                _circleHeaderIcon(
                  tooltip: 'الإعدادات والقارئ والجزء',
                  icon: Icons.menu_rounded,
                  onTap: _openQuickSettingsSheet,
                ),
                const SizedBox(width: 8),
                _circleHeaderIcon(
                  tooltip: 'الأذكار (الصباح، المساء، الصلاة، السفر، المنزل)',
                  icon: Icons.add_rounded,
                  onTap: _openAdhkarPickerSheet,
                ),
                const SizedBox(width: 8),
                _circleHeaderIcon(
                  tooltip: 'فهرس السور والبحث',
                  icon: Icons.search_rounded,
                  onTap: () {
                    if (_showSearchBar) {
                      setState(() => _showSearchBar = false);
                    } else {
                      _openSurahIndexAndSearch();
                    }
                  },
                ),
                const SizedBox(width: 8),
                _circleHeaderIcon(
                  tooltip: 'معلومات التطبيق المحفوظة',
                  icon: Icons.chat_bubble_outline_rounded,
                  badgeCount: _savedPosts.length,
                  onTap: _showSavedAppInfoSheet,
                ),
              ],
            ),
          ),
          if (_showSearchBar)
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 4),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          initialValue: _selectedSurahNumber,
                          isExpanded: true,
                          decoration: InputDecoration(
                            hintText: 'فهرس السور (اختر سورة)',
                            prefixIcon: const Icon(
                              Icons.list_alt_rounded,
                              color: fbBlue,
                              size: 20,
                            ),
                            filled: true,
                            fillColor: fbBg,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('كل السور (114)'),
                            ),
                            ..._surahIndex.map(
                              (entry) => DropdownMenuItem<int?>(
                                value: entry.key,
                                child: Text(
                                  '${entry.key}. ${entry.value}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: _selectSurahFromIndex,
                        ),
                      ),
                      if (_selectedSurahNumber != null) ...[
                        const SizedBox(width: 6),
                        _withHoverTooltip(
                          message: 'إظهار كل السور',
                          child: IconButton(
                            onPressed: () => _selectSurahFromIndex(null),
                            icon: const Icon(Icons.close, size: 20),
                            style: IconButton.styleFrom(backgroundColor: fbBg),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _wordSearchController,
                          focusNode: _wordSearchFocusNode,
                          onChanged: (_) => _applyFilters(),
                          decoration: InputDecoration(
                            hintText: 'كلمة داخل القرآن',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _wordSearchController.text.isEmpty
                                ? null
                                : _withHoverTooltip(
                                    message: 'مسح الكلمة',
                                    child: IconButton(
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: () {
                                        _wordSearchController.clear();
                                        _applyFilters();
                                      },
                                    ),
                                  ),
                            filled: true,
                            fillColor: fbBg,
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _ayahNumberController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _applyFilters(),
                          decoration: InputDecoration(
                            hintText: 'رقم الآية',
                            prefixIcon: const Icon(
                              Icons.format_list_numbered,
                              size: 19,
                            ),
                            suffixIcon: _ayahNumberController.text.isEmpty
                                ? null
                                : _withHoverTooltip(
                                    message: 'مسح رقم الآية',
                                    child: IconButton(
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: () {
                                        _ayahNumberController.clear();
                                        _applyFilters();
                                      },
                                    ),
                                  ),
                            filled: true,
                            fillColor: fbBg,
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: _navTabIcon(
                    index: 0,
                    tooltip: 'الرئيسية',
                    icon: Icons.home_rounded,
                    onTap: _resetFilters,
                  ),
                ),
                Expanded(
                  child: _navTabIcon(
                    index: 1,
                    tooltip: 'اختيار الجزء',
                    icon: Icons.group_outlined,
                    badgeCount: _selectedJuz,
                    onTap: () {
                      setState(() => _selectedTab = 1);
                      _openQuickSettingsSheet();
                    },
                  ),
                ),
                Expanded(
                  child: _navTabIcon(
                    index: 2,
                    tooltip: 'تشغيل / إيقاف التلاوة',
                    icon: Icons.ondemand_video_rounded,
                    onTap: () {
                      setState(() => _selectedTab = 2);
                      if (_activePostAudioId != null) {
                        _stopAudio();
                      } else if (_filteredPosts.isNotEmpty) {
                        _playPostRangeAudio(_filteredPosts.first);
                      }
                    },
                  ),
                ),
                Expanded(
                  child: _navTabIcon(
                    index: 3,
                    tooltip: 'الصفحات المقروءة',
                    icon: Icons.storefront_outlined,
                    onTap: () {
                      setState(() {
                        _selectedTab = 3;
                        _selectedFilter = 1;
                      });
                      _applyFilters();
                    },
                  ),
                ),
                Expanded(
                  key: _bellTabKey,
                  child: _navTabIcon(
                    index: 4,
                    tooltip: 'السور التي قرئت • $completedSurahs/114',
                    icon: Icons.notifications_none_rounded,
                    badgeCount: completedSurahs,
                    largeBadge: true,
                    onTap: () {
                      setState(() => _selectedTab = 4);
                      _showBellDropdownMenu();
                    },
                  ),
                ),
                Expanded(
                  child: _withHoverTooltip(
                    message: 'حسابي / تسجيل البيانات',
                    child: InkWell(
                      onTap: () {
                        setState(() => _selectedTab = 5);
                        _openProfilePage();
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: _selectedTab == 5
                                  ? fbBlue
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Center(
                          child: CircleAvatar(
                            radius: 14,
                            backgroundColor: fbIconBg,
                            backgroundImage: _profileImageBytes != null
                                ? MemoryImage(_profileImageBytes!)
                                : null,
                            child: _profileImageBytes == null
                                ? const Icon(
                                    Icons.person,
                                    size: 17,
                                    color: fbTextDark,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: fbDivider),
        ],
      ),
    );
  }

  Widget _circleHeaderIcon({
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
    int? badgeCount,
  }) {
    return _withHoverTooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: fbIconBg,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: fbTextDark, size: 22),
            ),
          ),
          if (badgeCount != null && badgeCount > 0)
            Positioned(
              top: -3,
              left: -3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeCount > 99 ? '99+' : '$badgeCount',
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
    );
  }

  Widget _navTabIcon({
    required int index,
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
    int? badgeCount,
    bool largeBadge = false,
  }) {
    final isSelected = _selectedTab == index;
    return _withHoverTooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected ? fbBlue : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 26, color: isSelected ? fbBlue : fbTextGrey),
                if (badgeCount != null)
                  Positioned(
                    top: largeBadge ? -8 : -5,
                    left: largeBadge ? -14 : -10,
                    child: Container(
                      constraints: BoxConstraints(
                        minWidth: largeBadge ? 22 : 16,
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: largeBadge ? 6.5 : 5.5,
                        vertical: largeBadge ? 2 : 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                        border: largeBadge
                            ? Border.all(color: Colors.white, width: 1.5)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: largeBadge ? 14.0 : 11.5,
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
    );
  }

  Widget _buildQuickControlsBar() {
    final activePost =
        (_activePostIndex != null &&
            _activePostIndex! >= 0 &&
            _activePostIndex! < _allPosts.length)
        ? _allPosts[_activePostIndex!]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_shouldShowDailyFiveAyahReminder) ...[
          Container(
            color: const Color(0xFFE7F3FF),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.auto_stories_rounded, color: fbBlue, size: 22),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'تذكير اليوم: اقرأ صفحة من مصحف المدينة للحفاظ على وردك.',
                    style: TextStyle(
                      color: fbTextDark,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _openDailyFiveAyahPost,
                  child: const Text(
                    'اقرأ الآن',
                    style: TextStyle(color: fbBlue, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'إخفاء اليوم',
                  icon: const Icon(Icons.close, size: 18, color: fbTextGrey),
                  onPressed: () =>
                      setState(() => _dailyReminderDismissed = true),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: fbDivider),
        ],
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              _withHoverTooltip(
                message: 'حسابي / تسجيل البيانات',
                child: GestureDetector(
                  onTap: _openProfilePage,
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: fbIconBg,
                    backgroundImage: _profileImageBytes != null
                        ? MemoryImage(_profileImageBytes!)
                        : null,
                    child: _profileImageBytes == null
                        ? const Icon(Icons.person, color: fbTextDark)
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: _openSurahIndexAndSearch,
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: fbDivider),
                    ),
                    child: Text(
                      _selectedSurahNumber != null
                          ? 'فهرس: ${_surahIndex.firstWhere((e) => e.key == _selectedSurahNumber, orElse: () => const MapEntry(1, 'الفاتحة')).value}'
                          : (_selectedJuz != null
                              ? 'الجزء $_selectedJuz • اضغط للفهرس'
                              : 'بم تفكر؟ افتح فهرس السور أو ابحث...'),
                      style: const TextStyle(color: fbTextDark, fontSize: 14.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _withHoverTooltip(
                message: 'إعدادات الجزء والخط والقارئ',
                child: IconButton(
                  onPressed: _openQuickSettingsSheet,
                  icon: const Icon(
                    Icons.photo_library_outlined,
                    color: Color(0xFF45BD62),
                    size: 26,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: SizedBox(
            height: 196,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                _withHoverTooltip(
                  message: 'إعدادات القراءة والتلاوة',
                  child: _buildCreateStoryTile(),
                ),
                const SizedBox(width: 8),
                _withHoverTooltip(
                  message: 'فتح أذكار الصباح',
                  child: _buildStoryCard(
                    title: 'أذكار الصباح',
                    subtitle: 'حصن اليوم',
                    icon: Icons.wb_sunny_rounded,
                    gradientColors: const [
                      Color(0xFF1565C0),
                      Color(0xFF42A5F5),
                    ],
                    onTap: () => _openAdhkarStory(
                      prefix: 'morning',
                      storyTitle: 'أذكار الصباح',
                      subtitle: 'تُقال من الفجر حتى شروق الشمس',
                      items: morningAdhkar,
                      accentColor: const Color(0xFF1565C0),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _withHoverTooltip(
                  message: 'فتح أذكار المساء',
                  child: _buildStoryCard(
                    title: 'أذكار المساء',
                    subtitle: 'سكينة الليل',
                    icon: Icons.nights_stay_rounded,
                    gradientColors: const [
                      Color(0xFF1B5E20),
                      Color(0xFF43A047),
                    ],
                    onTap: () => _openAdhkarStory(
                      prefix: 'evening',
                      storyTitle: 'أذكار المساء',
                      subtitle: 'تُقال من العصر حتى منتصف الليل',
                      items: eveningAdhkar,
                      accentColor: const Color(0xFF1B5E20),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_activePostAudioId != null) ...[
          Container(
            color: Colors.white,
            margin: const EdgeInsets.only(top: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_allPosts.isNotEmpty && _activePostIndex != null)
                  LinearProgressIndicator(
                    minHeight: 3,
                    value: ((_activePostIndex! + 1) / _allPosts.length)
                        .clamp(0.0, 1.0),
                    backgroundColor: const Color(0xFFE7F3FF),
                    valueColor: const AlwaysStoppedAnimation<Color>(fbBlue),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      _buildPostMushafAvatar(size: 32),
                      const SizedBox(width: 8),
                      if (_isAudioLoading)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(Icons.volume_up, color: fbBlue, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              activePost != null
                                  ? '${activePost.surahName} • ص ${activePost.pageNumber} • آية ${_activeAyahNumber ?? 1} • ${_selectedReciter.nameAr}'
                                  : 'آية ${_activeAyahNumber ?? 1} • ${_selectedReciter.nameAr}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: fbTextDark,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (_activePostIndex != null &&
                                _allPosts.isNotEmpty)
                              Text(
                                'صفحة ${_activePostIndex! + 1} من ${_allPosts.length}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: fbTextGrey,
                                ),
                              ),
                          ],
                        ),
                      ),
                      _withHoverTooltip(
                        message: 'الصفحة السابقة',
                        child: IconButton(
                          onPressed:
                              (_activePostIndex != null && _activePostIndex! > 0)
                                  ? _playPreviousPost
                                  : null,
                          icon: const Icon(Icons.skip_previous_rounded),
                          color: fbTextDark,
                          iconSize: 22,
                        ),
                      ),
                      _withHoverTooltip(
                        message: 'الصفحة التالية',
                        child: IconButton(
                          onPressed:
                              (_activePostIndex != null &&
                                      _activePostIndex! < _allPosts.length - 1)
                                  ? _playNextPost
                                  : null,
                          icon: const Icon(Icons.skip_next_rounded),
                          color: fbTextDark,
                          iconSize: 22,
                        ),
                      ),
                      _withHoverTooltip(
                        message: _autoFollowActivePost
                            ? 'إيقاف التتبع التلقائي'
                            : 'تفعيل التتبع التلقائي للصفحة النشطة',
                        child: IconButton(
                          onPressed: () {
                            final nextState = !_autoFollowActivePost;
                            setState(() => _autoFollowActivePost = nextState);
                            if (nextState && activePost != null) {
                              _scheduleAutoScrollToPost(
                                activePost.id,
                                force: true,
                              );
                            }
                          },
                          icon: Icon(
                            _autoFollowActivePost
                                ? Icons.my_location
                                : Icons.location_disabled,
                            color: _autoFollowActivePost ? fbBlue : fbTextGrey,
                            size: 20,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _stopAudio,
                        child: const Text('إيقاف'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCreateStoryTile() {
    return GestureDetector(
      onTap: _openQuickSettingsSheet,
      child: Container(
        width: 112,
        decoration: BoxDecoration(
          color: fbBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: fbDivider),
        ),
        child: Column(
          children: [
            Expanded(
              flex: 62,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(14),
                ),
                child: _profileImageBytes != null
                    ? Image.memory(
                        _profileImageBytes!,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        color: const Color(0xFFD8DADF),
                        child: const Center(
                          child: Icon(
                            Icons.person,
                            size: 48,
                            color: fbTextGrey,
                          ),
                        ),
                      ),
              ),
            ),
            Expanded(
              flex: 38,
              child: Container(
                color: Colors.white,
                width: double.infinity,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'إنشاء قصة',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: fbTextDark,
                        ),
                      ),
                    ),
                    Positioned(
                      top: -18,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: fbBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(
                          Icons.add,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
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

  Widget _buildStoryCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradientColors,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 112,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: gradientColors,
          ),
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: fbBlue, width: 2.5),
                color: Colors.white,
              ),
              child: Icon(icon, color: fbBlue, size: 18),
            ),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  void _jumpToLastReadPost() {
    if (_lastReadPostId == null) return;
    final idx = _filteredPosts.indexWhere((p) => p.id == _lastReadPostId);
    if (idx == -1) {
      _resetFilters();
    }
    final targetIndex = _filteredPosts.indexWhere(
      (p) => p.id == _lastReadPostId,
    );
    if (targetIndex == -1 || !_feedScrollController.hasClients) return;
    final approxOffset = (targetIndex * 390).toDouble();
    _feedScrollController.animateTo(
      approxOffset,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
    );
  }

  void _saveUserProfile({
    required String firstName,
    required String middleName,
    required String lastName,
    required String email,
    required String birthDate,
    Uint8List? imageBytes,
  }) {
    setState(() {
      _firstName = firstName;
      _middleName = middleName;
      _lastName = lastName;
      _email = email;
      _birthDate = birthDate;
      if (imageBytes != null) _profileImageBytes = imageBytes;
    });
    PrefsService.saveProfile(
      firstName: _firstName,
      middleName: _middleName,
      lastName: _lastName,
      email: _email,
      birthDate: _birthDate,
      imageBytes: _profileImageBytes,
    );
  }

  String _currentBackupJson() {
    return PrefsService.buildBackupJson(
      firstName: _firstName,
      middleName: _middleName,
      lastName: _lastName,
      email: _email,
      birthDate: _birthDate,
      readPosts: _readPosts,
      savedPosts: _savedPosts,
      adhkarRemaining: _adhkarRemaining,
      quranFontSize: _quranFontSize,
      mushafPageStyle: _mushafPageStyle,
      dailyReadCount: _dailyReadCount,
      dailyReadDate: _dailyReadDate,
      reciterId: _selectedReciter.id,
    );
  }

  void _toggleStatus(QuranPost post, bool isReadBtn) {
    final today = PrefsService.todayKey();
    setState(() {
      if (isReadBtn) {
        final wasRead = _readPosts.contains(post.id);
        if (wasRead) {
          _readPosts.remove(post.id);
        } else {
          _readPosts.add(post.id);
          _lastReadPostId = post.id;
          _dailyReadCount = (_dailyReadDate == today ? _dailyReadCount : 0) + 1;
          _dailyReadDate = today;
        }
      } else {
        _savedPosts.contains(post.id)
            ? _savedPosts.remove(post.id)
            : _savedPosts.add(post.id);
      }
      _applyFilters();
    });
    PrefsService.savePosts(_readPosts, _savedPosts);
    if (isReadBtn) {
      PrefsService.saveLastReadPostId(_lastReadPostId);
      PrefsService.saveDailyRead(_dailyReadCount, _dailyReadDate);
    }
  }

  Future<void> _copyFormattedPost(QuranPost post) async {
    final header =
        '${post.surahName} • صفحة ${post.pageNumber} (${post.fromAyah} - ${post.toAyah})';
    final formatted = '$header\n\n${post.ayahsText}\n\n— facequran';

    try {
      await Clipboard.setData(ClipboardData(text: formatted));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم نسخ صفحة المصحف بتنسيق واضح')),
        );
    } catch (e) {
      if (!mounted) return;
      _showFallbackCopyDialog(header, formatted, e.toString());
    }
  }

  void _showFallbackCopyDialog(String title, String text, String reason) {
    showDialog(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'نسخ يدوي • $title',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تعذر النسخ التلقائي ($reason). حدّد النص بالأسفل وانسخه:',
                  style: const TextStyle(fontSize: 12.5, color: fbTextGrey),
                ),
                const SizedBox(height: 10),
                SelectableText(
                  text,
                  style: const TextStyle(fontSize: 16, height: 1.8),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }

  void _applyFilters() {
    final rawSurah = _surahSearchController.text.trim();
    final rawWord = _wordSearchController.text.trim();
    final rawAyah = toEnglishNumbers(_ayahNumberController.text.trim());

    final surahQuery = _normalizeArabic(rawSurah);
    final wordQuery = _normalizeArabic(rawWord);
    final int? ayahQuery = int.tryParse(rawAyah);

    List<QuranPost> list = _allPosts;

    if (_selectedFilter == 1) {
      list = list.where((p) => _readPosts.contains(p.id)).toList();
    } else if (_selectedFilter == 2) {
      list = list.where((p) => _savedPosts.contains(p.id)).toList();
    } else if (_selectedFilter == 3) {
      list = list.where((p) => p.revelationType == 'مكية').toList();
    } else if (_selectedFilter == 4) {
      list = list.where((p) => p.revelationType == 'مدنية').toList();
    }

    if (_selectedSurahNumber != null) {
      list = list.where((p) => p.surahNumber == _selectedSurahNumber).toList();
    }

    if (_selectedJuz != null) {
      list = list.where((p) => p.juzNumbers.contains(_selectedJuz)).toList();
    }

    if (surahQuery.isNotEmpty) {
      final surahNumQuery = toEnglishNumbers(surahQuery);
      list = list.where((p) {
        final normSurah = _normalizeArabic(p.surahName);
        return normSurah.contains(surahQuery) ||
            p.surahNumber.toString() == surahNumQuery;
      }).toList();
    }

    if (wordQuery.isNotEmpty) {
      list = list
          .where((p) => p.normalizedSearchText.contains(wordQuery))
          .toList();
    }

    if (rawAyah.isNotEmpty) {
      if (ayahQuery != null && ayahQuery > 0) {
        list = list
            .where((p) => p.ayahs.any((a) => a.numberInSurah == ayahQuery))
            .toList();
      } else {
        list = const [];
      }
    }

    setState(() => _filteredPosts = list);
  }

  Future<void> _fetchQuran() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final rawJson = await rootBundle.loadString(quranAssetPath);
      final decoded = json.decode(rawJson);
      final dynamic rawSurahs = decoded is Map<String, dynamic>
          ? (decoded['data'] is Map<String, dynamic>
                ? decoded['data']['surahs']
                : decoded['surahs'])
          : decoded;

      if (rawSurahs is! List || rawSurahs.isEmpty) {
        throw const FormatException('بنية JSON لا تحتوي على قائمة surahs');
      }

      final Map<int, String> surahIndexMap = {};
      final Map<String, _PageSurahBucket> buckets = {};
      final List<String> bucketOrder = [];

      for (final surah in rawSurahs) {
        final int sNum = int.tryParse(surah['number'].toString()) ?? 1;
        final String sName = surah['name']?.toString() ?? '';
        surahIndexMap[sNum] = sName;
        final String rawRev = surah['revelationType']?.toString() ?? '';
        final String revType = (rawRev == 'Meccan' || rawRev == 'مكية')
            ? 'مكية'
            : 'مدنية';
        final List ayahs = surah['ayahs'] as List;

        for (final a in ayahs) {
          final int ayahNum =
              int.tryParse(a['numberInSurah'].toString()) ?? 1;
          final int pageNum = int.tryParse(a['page'].toString()) ?? 1;
          final int juzNum = int.tryParse(a['juz'].toString()) ?? 1;
          final String text = a['text']?.toString() ?? '';

          final key =
              '${pageNum.toString().padLeft(3, '0')}_${sNum.toString().padLeft(3, '0')}';
          final bucket = buckets.putIfAbsent(key, () {
            bucketOrder.add(key);
            return _PageSurahBucket(
              pageNumber: pageNum,
              surahNumber: sNum,
              surahName: sName,
              revelationType: revType,
              totalSurahAyahs: ayahs.length,
            );
          });
          bucket.juzNumbers.add(juzNum);
          bucket.ayahs.add(
            QuranAyahItem(numberInSurah: ayahNum, text: text),
          );
        }
      }

      bucketOrder.sort();
      final List<QuranPost> posts = [];

      for (final key in bucketOrder) {
        final b = buckets[key]!;
        if (b.ayahs.isEmpty) continue;

        final fromAyah = b.ayahs.first.numberInSurah;
        final toAyah = b.ayahs.last.numberInSurah;
        final startsHeader = fromAyah == 1;
        final isFullSurah = fromAyah == 1 && toAyah == b.totalSurahAyahs;

        final combinedText = b.ayahs
            .map((a) => '${a.text} (${a.numberInSurah})')
            .join(' ');

        posts.add(
          QuranPost(
            id: 'p${b.pageNumber}_s${b.surahNumber}_${fromAyah}_$toAyah',
            surahNumber: b.surahNumber,
            surahName: b.surahName,
            revelationType: b.revelationType,
            juzNumber: b.juzNumbers.isEmpty ? 1 : b.juzNumbers.first,
            juzNumbers: b.juzNumbers.isEmpty ? {1} : b.juzNumbers,
            pageNumber: b.pageNumber,
            fromAyah: fromAyah,
            toAyah: toAyah,
            ayahs: b.ayahs,
            ayahsText: combinedText,
            normalizedSearchText: _normalizeArabic(combinedText),
            isFullSurah: isFullSurah,
            startsWithSurahHeader: startsHeader,
          ),
        );
      }

      final sortedIndex = surahIndexMap.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));

      if (!mounted) return;
      setState(() {
        _allPosts = posts;
        _filteredPosts = posts;
        _surahIndex = sortedIndex;
        _isLoading = false;
      });
      _applyFilters();
      _consumePendingUnreadOpen();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'تعذر تحميل $quranAssetPath\n$e';
        _isLoading = false;
      });
    }
  }

  Future<List<dynamic>> _fetchTafsirForPost(QuranPost post) async {
    List<dynamic> surahAyahs;
    if (_tafsirCache.containsKey(post.surahNumber)) {
      surahAyahs = _tafsirCache[post.surahNumber]!;
    } else {
      final url = Uri.parse(
        'https://api.alquran.cloud/v1/surah/${post.surahNumber}/ar.muyassar',
      );
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        surahAyahs = data['data']['ayahs'];
        _tafsirCache[post.surahNumber] = surahAyahs;
      } else {
        throw Exception('تعذر تحميل التفسير');
      }
    }
    return [
      for (final a in post.ayahs)
        if (a.numberInSurah - 1 < surahAyahs.length)
          {
            'number': '${a.numberInSurah}',
            'text': surahAyahs[a.numberInSurah - 1]['text'].toString(),
          },
    ];
  }

  void _showTafsir(QuranPost post) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.all(16),
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _buildPostMushafAvatar(size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'التفسير الميسر • ${post.surahName} (ص ${post.pageNumber})',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: fbBlue,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const Divider(color: fbDivider),
              Expanded(
                child: FutureBuilder<List<dynamic>>(
                  future: _fetchTafsirForPost(post),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('تعذر تحميل التفسير، تحقق من الإنترنت.'),
                      );
                    }
                    final items = snapshot.data ?? const [];
                    return ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, i) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'آية (${items[i]['number']})',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: fbBlue,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            items[i]['text'] ?? '',
                            style: const TextStyle(fontSize: 16, height: 1.7),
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
    );
  }

  void _openProfilePage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: UserProfilePage(
            firstName: _firstName,
            middleName: _middleName,
            lastName: _lastName,
            email: _email,
            birthDate: _birthDate,
            imageBytes: _profileImageBytes,
            readCount: _readPosts.length,
            savedCount: _savedPosts.length,
            backupJsonProvider: _currentBackupJson,
            onRestoreBackup: (rawJson) async {
              final ok = await PrefsService.restoreBackupJson(rawJson);
              if (ok && mounted) {
                await _initializeApp();
              }
              return ok;
            },
            onSave: _saveUserProfile,
            onResetAllData: _resetAllLocalData,
          ),
        ),
      ),
    );
  }

  Widget _singleLineActionButton({
    required VoidCallback onPressed,
    required IconData icon,
    required Color iconColor,
    required String label,
    required Color labelColor,
    required String tooltip,
  }) {
    return Expanded(
      child: _withHoverTooltip(
        message: tooltip,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: iconColor, size: 18),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSurahHeaderBanner(QuranPost post, {required bool isRead}) {
    final showBasmala = post.surahNumber != 1 && post.surahNumber != 9;
    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: isRead ? const Color(0xFFD7EEDB) : const Color(0xFFEDE4CC),
            border: Border.all(color: const Color(0xFF8C7A4B), width: 1.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            post.surahName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Color(0xFF3E3219),
            ),
          ),
        ),
        if (showBasmala)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF4A3E23),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildClassicPostBody(
    QuranPost post, {
    required bool isRead,
    required bool isPlayingPost,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isRead ? readVerseBg : const Color(0xFFF0F6FF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          if (post.startsWithSurahHeader)
            _buildSurahHeaderBanner(post, isRead: isRead),
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: _quranFontSize,
                height: 2.15,
                color: fbTextDark,
              ),
              children: [
                for (final ayah in post.ayahs) ...[
                  TextSpan(
                    text: '${ayah.text} ',
                    style: (isPlayingPost &&
                            _activeAyahNumber == ayah.numberInSurah)
                        ? const TextStyle(
                            color: fbBlue,
                            fontWeight: FontWeight.bold,
                            backgroundColor: Color(0xFFDCEBFF),
                          )
                        : null,
                  ),
                  TextSpan(
                    text: '(${ayah.numberInSurah}) ',
                    style: TextStyle(
                      color: (isPlayingPost &&
                              _activeAyahNumber == ayah.numberInSurah)
                          ? fbBlue
                          : fbTextGrey,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
            textAlign: TextAlign.justify,
            textDirection: TextDirection.rtl,
          ),
        ],
      ),
    );
  }

  Widget _buildMushafPageBody(
    QuranPost post, {
    required bool isRead,
    required bool isPlayingPost,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
        decoration: BoxDecoration(
          color: isRead ? const Color(0xFFEAF5EC) : const Color(0xFFFAF7F0),
          border: Border.all(
            color: isRead ? readCardBorder : const Color(0xFF8C7A4B),
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Text(
                    'الجزء ${post.juzNumber}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF5C4E2E),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    post.surahName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF5C4E2E),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(
                color: isRead ? readVerseBg : const Color(0xFFFDFBF6),
                border: Border.all(
                  color: const Color(0xFFB7A57A).withValues(alpha: 0.7),
                  width: 0.9,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (post.startsWithSurahHeader)
                    _buildSurahHeaderBanner(post, isRead: isRead),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: _quranFontSize,
                        height: 2.25,
                        color: fbTextDark,
                      ),
                      children: [
                        for (final ayah in post.ayahs) ...[
                          TextSpan(
                            text: '${ayah.text} ',
                            style: (isPlayingPost &&
                                    _activeAyahNumber == ayah.numberInSurah)
                                ? const TextStyle(
                                    color: fbBlue,
                                    fontWeight: FontWeight.bold,
                                    backgroundColor: Color(0xFFDCEBFF),
                                  )
                                : null,
                          ),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: (isPlayingPost &&
                                        _activeAyahNumber == ayah.numberInSurah)
                                    ? fbBlue.withValues(alpha: 0.14)
                                    : const Color(0xFFF0E8D5),
                                border: Border.all(
                                  color: (isPlayingPost &&
                                          _activeAyahNumber ==
                                              ayah.numberInSurah)
                                      ? fbBlue
                                      : const Color(0xFF8C7A4B),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                '${ayah.numberInSurah}',
                                style: TextStyle(
                                  fontSize: (_quranFontSize * 0.52)
                                      .clamp(11.0, 15.0),
                                  fontWeight: FontWeight.bold,
                                  color: (isPlayingPost &&
                                          _activeAyahNumber ==
                                              ayah.numberInSurah)
                                      ? fbBlue
                                      : const Color(0xFF4A3E23),
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ),
                          const TextSpan(text: ' '),
                        ],
                      ],
                    ),
                    textAlign: TextAlign.justify,
                    textDirection: TextDirection.rtl,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                'صفحة ${post.pageNumber} • ${post.revelationType}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF5C4E2E),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final double topInset = mediaQuery.viewPadding.top;
    final double bottomInset = mediaQuery.viewPadding.bottom;

    return Scaffold(
      backgroundColor: fbBg,
      body: Column(
        children: [
          _buildFacebookTopHeader(topInset),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: fbBlue))
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (notification) {
                          if (notification is ScrollStartNotification &&
                              notification.dragDetails != null) {
                            _lastManualScrollAt = DateTime.now();
                          }
                          return false;
                        },
                        child: ListView.builder(
                          controller: _feedScrollController,
                          padding: EdgeInsets.only(bottom: 24 + bottomInset),
                          itemCount:
                              _filteredPosts.length +
                              1 +
                              (_loadError != null && _allPosts.isEmpty ? 1 : 0) +
                              (_filteredPosts.isEmpty && _allPosts.isNotEmpty
                                  ? 1
                                  : 0),
                          itemBuilder: (context, index) {
                            if (index == 0) return _buildQuickControlsBar();
                            if (_loadError != null && _allPosts.isEmpty) {
                              return Card(
                                margin: const EdgeInsets.all(12),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Text(_loadError!),
                                ),
                              );
                            }
                            if (_filteredPosts.isEmpty && _allPosts.isNotEmpty) {
                              return Card(
                                margin: const EdgeInsets.all(12),
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    children: [
                                      const Icon(
                                        Icons.search_off_rounded,
                                        size: 38,
                                        color: fbTextGrey,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _selectedJuz != null
                                            ? 'لا توجد صفحات مطابقة للجزء $_selectedJuz مع الفلاتر الحالية.'
                                            : 'لا توجد نتائج مطابقة للبحث الحالي.',
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 12),
                                      ElevatedButton(
                                        onPressed: _resetFilters,
                                        child: const Text('إعادة ضبط الفلاتر'),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            final post = _filteredPosts[index - 1];
                            final isRead = _readPosts.contains(post.id);
                            final isSaved = _savedPosts.contains(post.id);
                            final isLastRead = _lastReadPostId == post.id;
                            final isPlayingPost =
                                _activePostAudioId == post.id ||
                                (_activeSurahNumber == post.surahNumber &&
                                    _activeAyahNumber != null &&
                                    post.ayahs.any(
                                      (a) =>
                                          a.numberInSurah == _activeAyahNumber,
                                    ));

                            return Container(
                              key: _keyForPost(post.id),
                              margin: const EdgeInsets.only(top: 8),
                              decoration: BoxDecoration(
                                color: isRead ? readCardBg : Colors.white,
                                border: Border.all(
                                  color: isLastRead
                                      ? fbBlue
                                      : (isRead
                                            ? readCardBorder
                                            : Colors.transparent),
                                  width: isLastRead || isRead ? 1.5 : 0,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ListTile(
                                    leading: _buildPostMushafAvatar(size: 40),
                                    title: Text(
                                      'صفحة ${post.pageNumber} • ${post.surahName}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: Text(
                                      'الجزء ${post.juzNumber} • آيات ${post.fromAyah}–${post.toAyah} • ${post.revelationType}',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _withHoverTooltip(
                                          message: _mushafPageStyle
                                              ? 'التبديل إلى الشكل الكلاسيكي للبوست'
                                              : 'التبديل إلى شكل صفحة المصحف',
                                          child: IconButton(
                                            onPressed: _togglePostStyle,
                                            icon: Icon(
                                              _mushafPageStyle
                                                  ? Icons.view_agenda_outlined
                                                  : Icons.menu_book_rounded,
                                              size: 20,
                                              color: _mushafPageStyle
                                                  ? const Color(0xFF8C7A4B)
                                                  : fbBlue,
                                            ),
                                          ),
                                        ),
                                        _withHoverTooltip(
                                          message: isPlayingPost
                                              ? 'إيقاف التلاوة'
                                              : 'تلاوة مستمرة للصفحة بدءاً من آية ${post.fromAyah}',
                                          child: IconButton(
                                            onPressed: () =>
                                                _playPostRangeAudio(post),
                                            icon: Icon(
                                              isPlayingPost
                                                  ? Icons.stop_circle
                                                  : Icons.headphones,
                                              color: isPlayingPost
                                                  ? fbBlue
                                                  : fbTextGrey,
                                            ),
                                          ),
                                        ),
                                        _withHoverTooltip(
                                          message: 'نسخ صفحة المصحف بتنسيق واضح',
                                          child: IconButton(
                                            onPressed: () =>
                                                _copyFormattedPost(post),
                                            icon: const Icon(
                                              Icons.copy,
                                              size: 19,
                                              color: fbTextGrey,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _mushafPageStyle
                                      ? _buildMushafPageBody(
                                          post,
                                          isRead: isRead,
                                          isPlayingPost: isPlayingPost,
                                        )
                                      : _buildClassicPostBody(
                                          post,
                                          isRead: isRead,
                                          isPlayingPost: isPlayingPost,
                                        ),
                                  const Divider(height: 1, color: fbDivider),
                                  Row(
                                    children: [
                                      _singleLineActionButton(
                                        onPressed: () =>
                                            _toggleStatus(post, true),
                                        icon: isRead
                                            ? Icons.check_circle
                                            : Icons.thumb_up_outlined,
                                        iconColor: isRead
                                            ? readCardBorder
                                            : fbTextGrey,
                                        label: 'قرأت',
                                        labelColor: isRead
                                            ? readCardBorder
                                            : fbTextGrey,
                                        tooltip: isRead
                                            ? 'إلغاء تحديد المقروء'
                                            : 'تحديد الصفحة كمقروءة',
                                      ),
                                      _singleLineActionButton(
                                        onPressed: () =>
                                            _toggleStatus(post, false),
                                        icon: isSaved
                                            ? Icons.bookmark
                                            : Icons.bookmark_border,
                                        iconColor: isSaved
                                            ? const Color(0xFFB8860B)
                                            : fbTextGrey,
                                        label: 'حفظت',
                                        labelColor: isSaved
                                            ? const Color(0xFFB8860B)
                                            : fbTextGrey,
                                        tooltip: isSaved
                                            ? 'إزالة من المحفوظات'
                                            : 'حفظ الصفحة',
                                      ),
                                      _singleLineActionButton(
                                        onPressed: () => _showTafsir(post),
                                        icon: Icons.menu_book_outlined,
                                        iconColor: fbTextGrey,
                                        label: 'تفسير',
                                        labelColor: fbTextGrey,
                                        tooltip: 'عرض التفسير الميسر',
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PageSurahBucket {
  final int pageNumber;
  final int surahNumber;
  final String surahName;
  final String revelationType;
  final int totalSurahAyahs;
  final Set<int> juzNumbers = {};
  final List<QuranAyahItem> ayahs = [];

  _PageSurahBucket({
    required this.pageNumber,
    required this.surahNumber,
    required this.surahName,
    required this.revelationType,
    required this.totalSurahAyahs,
  });
}

class UserProfilePage extends StatefulWidget {
  final String firstName;
  final String middleName;
  final String lastName;
  final String email;
  final String birthDate;
  final Uint8List? imageBytes;
  final int readCount;
  final int savedCount;
  final String Function() backupJsonProvider;
  final Future<bool> Function(String rawJson) onRestoreBackup;
  final void Function({
    required String firstName,
    required String middleName,
    required String lastName,
    required String email,
    required String birthDate,
    Uint8List? imageBytes,
  })
  onSave;
  final Future<void> Function() onResetAllData;

  const UserProfilePage({
    super.key,
    required this.firstName,
    required this.middleName,
    required this.lastName,
    required this.email,
    required this.birthDate,
    required this.imageBytes,
    required this.readCount,
    required this.savedCount,
    required this.backupJsonProvider,
    required this.onRestoreBackup,
    required this.onSave,
    required this.onResetAllData,
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstCtrl;
  late final TextEditingController _middleCtrl;
  late final TextEditingController _lastCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _dobCtrl;
  Uint8List? _draftImageBytes;

  @override
  void initState() {
    super.initState();
    _firstCtrl = TextEditingController(text: widget.firstName);
    _middleCtrl = TextEditingController(text: widget.middleName);
    _lastCtrl = TextEditingController(text: widget.lastName);
    _emailCtrl = TextEditingController(text: widget.email);
    _dobCtrl = TextEditingController(text: widget.birthDate);
    _draftImageBytes = widget.imageBytes;
  }

  @override
  void dispose() {
    _firstCtrl.dispose();
    _middleCtrl.dispose();
    _lastCtrl.dispose();
    _emailCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImageFromSource(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 75,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() => _draftImageBytes = bytes);
  }

  Future<void> _pickImage() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: Color(0xFF1877F2),
                ),
                title: const Text('اختيار من المعرض'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _pickImageFromSource(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: Color(0xFF1877F2),
                ),
                title: const Text('التقاط صورة بالكاميرا'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _pickImageFromSource(ImageSource.camera);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  DateTime? _parseBirthDate(String raw) {
    final trimmed = toEnglishNumbers(raw.trim());
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) return parsed;
    final parts = trimmed.split(RegExp(r'[-/]'));
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    return null;
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final initial = _parseBirthDate(_dobCtrl.text) ?? DateTime(1980, 10, 1);
    final safeInitial = initial.isAfter(now) ? DateTime(1980, 10, 1) : initial;

    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: DateTime(1920, 1, 1),
      lastDate: now,
      helpText: 'اختر تاريخ الميلاد',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
      builder: (ctx, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: Theme.of(ctx).colorScheme.copyWith(
              primary: const Color(0xFF1877F2),
            ),
          ),
          child: child!,
        ),
      ),
    );
    if (picked == null || !mounted) return;

    final formatted =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    setState(() => _dobCtrl.text = formatted);
  }

  Future<void> _sendBackupToGmail() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل بريد Gmail أولاً لحفظ وإرسال النسخة.')),
      );
      return;
    }

    final backup = widget.backupJsonProvider();
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {
        'subject': 'نسخة احتياطية facequran',
        'body': backup,
      },
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      await Clipboard.setData(ClipboardData(text: backup));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم نسخ النسخة الاحتياطية؛ الصقها في Gmail أو أي تطبيق.'),
        ),
      );
    }
  }

  Future<void> _openRestoreDialog() async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('استرجاع البيانات من نسخة Gmail'),
          content: TextField(
            controller: ctrl,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'الصق نص النسخة الاحتياطية JSON هنا...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final ok = await widget.onRestoreBackup(ctrl.text.trim());
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'تم استرجاع البيانات بنجاح.'
                          : 'صيغة النسخة الاحتياطية غير صحيحة.',
                    ),
                  ),
                );
              },
              child: const Text('استعادة'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('حسابي / تسجيل البيانات')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: GestureDetector(
                    onTap: _pickImage,
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 48,
                          backgroundColor: const Color(0xFFE4E6EB),
                          backgroundImage: _draftImageBytes != null
                              ? MemoryImage(_draftImageBytes!)
                              : null,
                          child: _draftImageBytes == null
                              ? const Icon(Icons.person, size: 48)
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(
                              color: Color(0xFF1877F2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.camera_alt,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _firstCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الاسم الأول',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'مطلوب' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _middleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الاسم الأوسط',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _lastCtrl,
                        decoration: const InputDecoration(
                          labelText: 'الاسم الأخير',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'مطلوب' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _dobCtrl,
                        readOnly: true,
                        onTap: _pickBirthDate,
                        decoration: InputDecoration(
                          labelText: 'تاريخ الميلاد',
                          hintText: 'اضغط لاختيار التاريخ من التقويم',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: _pickBirthDate,
                            icon: const Icon(
                              Icons.calendar_month_rounded,
                              color: Color(0xFF1877F2),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني (Gmail للاسترجاع)',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || !v.contains('@'))
                            ? 'غير صالح'
                            : null,
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            if (_formKey.currentState!.validate()) {
                              widget.onSave(
                                firstName: _firstCtrl.text.trim(),
                                middleName: _middleCtrl.text.trim(),
                                lastName: _lastCtrl.text.trim(),
                                email: _emailCtrl.text.trim(),
                                birthDate: _dobCtrl.text.trim(),
                                imageBytes: _draftImageBytes,
                              );
                              Navigator.pop(context);
                            }
                          },
                          icon: const Icon(Icons.save),
                          label: const Text('حفظ البيانات'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _sendBackupToGmail,
                              icon: const Icon(Icons.mark_email_unread_outlined),
                              label: const Text('إرسال نسخة لـ Gmail'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openRestoreDialog,
                              icon: const Icon(Icons.restore),
                              label: const Text('استرجاع البيانات'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const AboutAppPage(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.info_outline),
                          label: const Text('معلومات عن التطبيق'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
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
}
