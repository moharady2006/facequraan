import 'dart:convert';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'adhkar_data.dart';
import 'about_app_page.dart';

void main() {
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
  runApp(const FaceQuranApp());
}

class FaceQuranApp extends StatelessWidget {
  const FaceQuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
        child: QuranFeedPage(),
      ),
    );
  }
}

String toArabicNumbers(dynamic input) {
  const english = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  String str = input.toString();
  for (int i = 0; i < english.length; i++) {
    str = str.replaceAll(english[i], arabic[i]);
  }
  return str;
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

class PrefsService {
  static String todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static Future<void> saveDailyRead(int count, String date) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('daily_read_count', count);
    await prefs.setString('daily_read_date', date);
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
  });
}

class QuranFeedPage extends StatefulWidget {
  const QuranFeedPage({super.key});

  @override
  State<QuranFeedPage> createState() => _QuranFeedPageState();
}

class _QuranFeedPageState extends State<QuranFeedPage> {
  static const fbBlue = Color(0xFF1877F2);
  static const fbBg = Color(0xFFF0F2F5);
  static const fbTextDark = Color(0xFF050505);
  static const fbTextGrey = Color(0xFF65676B);
  static const fbDivider = Color(0xFFCED0D4);
  static const quranAssetPath = 'lib/assets/quran_uthmani.json';

  final ScrollController _feedScrollController = ScrollController();
  final List<QuranPost> _allPosts = [];
  List<QuranPost> _filteredPosts = [];
  final Set<String> _readPosts = {};
  final Set<String> _savedPosts = {};

  bool _isLoading = true;
  bool _dailyReminderDismissed = false;
  int _selectedTab = 0;
  int _selectedFilter = 0;
  int? _selectedJuz;
  int _dailyReadCount = 0;
  String _dailyReadDate = PrefsService.todayKey();
  Uint8List? _profileImageBytes;

  @override
  void initState() {
    super.initState();
    _loadInitialState();
  }

  Future<void> _loadInitialState() async {
    final prefs = await SharedPreferences.getInstance();
    final today = PrefsService.todayKey();
    final savedDate = prefs.getString('daily_read_date') ?? today;
    final dailyCount = savedDate == today
        ? (prefs.getInt('daily_read_count') ?? 0)
        : 0;
    final readList = prefs.getStringList('read_posts') ?? const [];
    final savedList = prefs.getStringList('saved_posts') ?? const [];

    Uint8List? imgBytes;
    final b64 = prefs.getString('user_profile_image_b64');
    if (b64 != null && b64.isNotEmpty) {
      try {
        imgBytes = base64Decode(b64);
      } catch (_) {
        imgBytes = null;
      }
    }

    final rawJson = await rootBundle.loadString(quranAssetPath);
    final decoded = json.decode(rawJson);
    final rawSurahs = decoded is Map<String, dynamic>
        ? (decoded['data'] is Map<String, dynamic>
            ? decoded['data']['surahs']
            : decoded['surahs'])
        : decoded;

    final posts = <QuranPost>[];
    if (rawSurahs is List) {
      for (final surah in rawSurahs) {
        final int sNum = surah['number'];
        final String sName = surah['name']?.toString() ?? '';
        final String rawRev = surah['revelationType']?.toString() ?? '';
        final String revType =
            (rawRev == 'Meccan' || rawRev == 'مكية') ? 'مكية' : 'مدنية';
        final List ayahs = surah['ayahs'] as List;
        final int totalAyahs = ayahs.length;

        for (int i = 0; i < totalAyahs; i += 5) {
          final int end = (i + 5 < totalAyahs) ? i + 5 : totalAyahs;
          final chunk = ayahs.sublist(i, end);
          final ayahItems = chunk
              .map(
                (a) => QuranAyahItem(
                  numberInSurah:
                      int.tryParse(a['numberInSurah'].toString()) ?? 1,
                  text: a['text']?.toString() ?? '',
                ),
              )
              .toList();
          final combinedText = ayahItems
              .map((a) => '${a.text} ﴿${toArabicNumbers(a.numberInSurah)}﴾')
              .join(' ');
          posts.add(
            QuranPost(
              id: '${sNum}_${chunk.first['numberInSurah']}_${chunk.last['numberInSurah']}',
              surahNumber: sNum,
              surahName: sName,
              revelationType: revType,
              juzNumber: int.tryParse(chunk.first['juz'].toString()) ?? 1,
              juzNumbers: {
                for (final a in chunk)
                  if (a['juz'] != null) int.tryParse(a['juz'].toString()) ?? 1,
              },
              pageNumber: chunk.first['page'] ?? 1,
              fromAyah: chunk.first['numberInSurah'],
              toAyah: chunk.last['numberInSurah'],
              ayahs: ayahItems,
              ayahsText: combinedText,
              normalizedSearchText: _normalizeArabic(combinedText),
              isFullSurah: totalAyahs <= 10,
            ),
          );
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _allPosts
        ..clear()
        ..addAll(posts);
      _filteredPosts = List<QuranPost>.from(posts);
      _readPosts
        ..clear()
        ..addAll(readList);
      _savedPosts
        ..clear()
        ..addAll(savedList);
      _dailyReadDate = today;
      _dailyReadCount = dailyCount;
      _profileImageBytes = imgBytes;
      _isLoading = false;
    });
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

    setState(() {
      _selectedTab = 0;
      _selectedFilter = 0;
      _selectedJuz = null;
      _filteredPosts = List<QuranPost>.from(_allPosts);
    });

    final idx = _filteredPosts.indexWhere((p) => p.id == target.id);
    if (idx != -1 && _feedScrollController.hasClients) {
      final approxOffset = (idx * 310).toDouble();
      _feedScrollController.animateTo(
        approxOffset,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _markPostRead(QuranPost post) async {
    final today = PrefsService.todayKey();
    final wasRead = _readPosts.contains(post.id);
    setState(() {
      if (wasRead) {
        _readPosts.remove(post.id);
      } else {
        _readPosts.add(post.id);
        _dailyReadDate = today;
        _dailyReadCount = (_dailyReadDate == today ? _dailyReadCount : 0) + 1;
      }
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('read_posts', _readPosts.toList());
    await PrefsService.saveDailyRead(_dailyReadCount, _dailyReadDate);
  }

  Widget _buildDailyReminderBanner() {
    if (!_shouldShowDailyFiveAyahReminder) return const SizedBox.shrink();
    return Column(
      children: [
        Container(
          color: const Color(0xFFE7F3FF),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.auto_stories_rounded, color: fbBlue, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'تذكير اليوم: اقرأ بوستاً من ${toArabicNumbers(5)} آيات للحفاظ على وردك.',
                  style: const TextStyle(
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
                onPressed: () => setState(() => _dailyReminderDismissed = true),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: fbDivider),
      ],
    );
  }

  @override
  void dispose() {
    _feedScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fbBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: Row(
          children: [
            if (_profileImageBytes != null) ...[
              CircleAvatar(
                radius: 16,
                backgroundImage: MemoryImage(_profileImageBytes!),
              ),
              const SizedBox(width: 8),
            ],
            const Text(
              'facequran',
              style: TextStyle(color: fbBlue, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: fbBlue))
          : Column(
              children: [
                _buildDailyReminderBanner(),
                Expanded(
                  child: ListView.builder(
                    controller: _feedScrollController,
                    padding: const EdgeInsets.all(10),
                    itemCount: _filteredPosts.length,
                    itemBuilder: (context, index) {
                      final post = _filteredPosts[index];
                      final isRead = _readPosts.contains(post.id);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${post.surahName} (${toArabicNumbers(post.fromAyah)} - ${toArabicNumbers(post.toAyah)})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: fbBlue,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                post.ayahsText,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 21, height: 2),
                              ),
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () => _markPostRead(post),
                                  icon: Icon(
                                    isRead
                                        ? Icons.check_circle
                                        : Icons.thumb_up_outlined,
                                    color: isRead ? Colors.green : fbTextGrey,
                                  ),
                                  label: Text(
                                    isRead ? 'تمت القراءة' : 'قرأت',
                                    style: TextStyle(
                                      color: isRead ? Colors.green : fbTextGrey,
                                    ),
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
    );
  }
}
