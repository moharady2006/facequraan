import 'package:shared_preferences/shared_preferences.dart';

class AdhanVoice {
  final String id;
  final String nameAr;
  final String assetOrUrl;
  final bool isAsset;

  const AdhanVoice({
    required this.id,
    required this.nameAr,
    required this.assetOrUrl,
    this.isAsset = false,
  });
}

const String defaultAdhanVoiceId = 'naqshbandi';
const String _selectedAdhanVoiceKey = 'selected_adhan_voice_id_v1';

const List<AdhanVoice> adhanVoices = [
  AdhanVoice(
    id: 'naqshbandi',
    nameAr: 'الشيخ سيد النقشبندي (الأساسي)',
    assetOrUrl: 'assets/audio/naqshbandi_adhan.mp3',
    isAsset: true,
  ),
  AdhanVoice(
    id: 'makkah',
    nameAr: 'أذان الحرم المكي',
    assetOrUrl: 'https://www.islamcan.com/audio/adhan/azan1.mp3',
  ),
  AdhanVoice(
    id: 'madinah',
    nameAr: 'أذان المسجد النبوي',
    assetOrUrl: 'https://www.islamcan.com/audio/adhan/azan2.mp3',
  ),
  AdhanVoice(
    id: 'alafasy',
    nameAr: 'مشاري راشد العفاسي',
    assetOrUrl: 'https://www.islamcan.com/audio/adhan/azan3.mp3',
  ),
];

AdhanVoice adhanVoiceById(String? id) {
  return adhanVoices.firstWhere(
    (v) => v.id == id,
    orElse: () => adhanVoices.first,
  );
}

Future<AdhanVoice> loadSavedAdhanVoice() async {
  final prefs = await SharedPreferences.getInstance();
  final savedId = prefs.getString(_selectedAdhanVoiceKey) ?? defaultAdhanVoiceId;
  return adhanVoiceById(savedId);
}

Future<void> saveSelectedAdhanVoiceId(String id) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_selectedAdhanVoiceKey, id);
}
