/// نموذج بيانات موحّد لحلقات قصص الأنبياء الصوتية.
class ProphetStoryAudio {
  final String id;
  final String prophetName; // الاسم الموحّد للعرض والفهرسة
  final String episodeTitle; // عنوان الحلقة الفعلي في السلسلة الصوتية
  final int order; // ترتيب السيرة / الظهور
  final String summary;
  final String narratorName;
  final String sourceName;
  final String audioUrl; // رابط MP3 مباشر إن وُجد
  final String archiveIdentifier; // معرّف المجموعة على Archive.org كبديل
  final int trackIndex; // رقم المقطع داخل مجموعة Archive.org (يبدأ من 0)
  final Duration? duration;

  const ProphetStoryAudio({
    required this.id,
    required this.prophetName,
    required this.episodeTitle,
    required this.order,
    required this.summary,
    required this.narratorName,
    required this.sourceName,
    this.audioUrl = '',
    this.archiveIdentifier = '',
    this.trackIndex = 0,
    this.duration,
  });

  bool get hasDirectUrl => audioUrl.trim().isNotEmpty;
  bool get hasArchiveSource => archiveIdentifier.trim().isNotEmpty;
  bool get isPlayable => hasDirectUrl || hasArchiveSource;

  /// يبني رابط التحميل المباشر من Archive.org عند تمرير اسم الملف النهائي.
  String archiveDownloadUrl(String fileName) {
    if (archiveIdentifier.trim().isEmpty || fileName.trim().isEmpty) {
      return '';
    }
    return 'https://archive.org/download/'
        '${Uri.encodeComponent(archiveIdentifier.trim())}/'
        '${Uri.encodeComponent(fileName.trim())}';
  }
}

/// مرجع ثابت بأسماء الأنبياء الموحّدة (25 نبياً) لمنع النقص أو اختلاف التسمية.
const List<String> canonicalProphetNames = [
  'آدم عليه السلام',
  'إدريس عليه السلام',
  'نوح عليه السلام',
  'هود عليه السلام',
  'صالح عليه السلام',
  'إبراهيم عليه السلام',
  'لوط عليه السلام',
  'إسماعيل عليه السلام',
  'إسحاق عليه السلام',
  'يعقوب عليه السلام',
  'يوسف عليه السلام',
  'أيوب عليه السلام',
  'شعيب عليه السلام',
  'موسى عليه السلام',
  'هارون عليه السلام',
  'ذو الكفل عليه السلام',
  'داود عليه السلام',
  'سليمان عليه السلام',
  'إلياس عليه السلام',
  'اليسع عليه السلام',
  'يونس عليه السلام',
  'زكريا عليه السلام',
  'يحيى عليه السلام',
  'عيسى عليه السلام',
  'محمد ﷺ',
];

/// قائمة الحلقات الصوتية — استبدل `archiveIdentifier` و`audioUrl` بالسلسلة المعتمدة لديك.
const List<ProphetStoryAudio> prophetStoriesAudio = [
  ProphetStoryAudio(
    id: 'adam',
    prophetName: 'آدم عليه السلام',
    episodeTitle: 'قصة آدم عليه السلام — خلق الإنسان والهداية',
    order: 1,
    summary: 'نشأة الخلق، تكريم آدم، والابتلاء ثم التوبة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 0,
  ),
  ProphetStoryAudio(
    id: 'idris',
    prophetName: 'إدريس عليه السلام',
    episodeTitle: 'قصة إدريس عليه السلام',
    order: 2,
    summary: 'النبوة المبكرة، الصدق، ورفع المكانة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 1,
  ),
  ProphetStoryAudio(
    id: 'nuh',
    prophetName: 'نوح عليه السلام',
    episodeTitle: 'قصة نوح عليه السلام والطوفان',
    order: 3,
    summary: 'الدعوة الطويلة، بناء السفينة، ونجاة المؤمنين.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 2,
  ),
  ProphetStoryAudio(
    id: 'hud',
    prophetName: 'هود عليه السلام',
    episodeTitle: 'قصة هود عليه السلام وقوم عاد',
    order: 4,
    summary: 'إنذار عاد ومآل التكذيب.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 3,
  ),
  ProphetStoryAudio(
    id: 'salih',
    prophetName: 'صالح عليه السلام',
    episodeTitle: 'قصة صالح عليه السلام والناقة',
    order: 5,
    summary: 'آية الناقة في ثمود وعاقبة الطغيان.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 4,
  ),
  ProphetStoryAudio(
    id: 'ibrahim',
    prophetName: 'إبراهيم عليه السلام',
    episodeTitle: 'قصة إبراهيم خليل الرحمن',
    order: 6,
    summary: 'مناظرة الأصنام، النار، وبناء الكعبة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 5,
  ),
  ProphetStoryAudio(
    id: 'lut',
    prophetName: 'لوط عليه السلام',
    episodeTitle: 'قصة لوط عليه السلام',
    order: 7,
    summary: 'الأمر بالمعروف والنجاة من العذاب.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 6,
  ),
  ProphetStoryAudio(
    id: 'ismail',
    prophetName: 'إسماعيل عليه السلام',
    episodeTitle: 'قصة إسماعيل عليه السلام',
    order: 8,
    summary: 'الصبر، التسليم، ورفع قواعد البيت.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 7,
  ),
  ProphetStoryAudio(
    id: 'ishaq',
    prophetName: 'إسحاق عليه السلام',
    episodeTitle: 'قصة إسحاق عليه السلام',
    order: 9,
    summary: 'البشارة والبركة في ذرية إبراهيم.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 8,
  ),
  ProphetStoryAudio(
    id: 'yaqub',
    prophetName: 'يعقوب عليه السلام',
    episodeTitle: 'قصة يعقوب عليه السلام',
    order: 10,
    summary: 'الصبر الجميل وحسن الظن بالله.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 9,
  ),
  ProphetStoryAudio(
    id: 'yusuf',
    prophetName: 'يوسف عليه السلام',
    episodeTitle: 'قصة يوسف عليه السلام — أحسن القصص',
    order: 11,
    summary: 'الرؤيا، الابتلاء، العفة، والتمكين.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 10,
  ),
  ProphetStoryAudio(
    id: 'ayyub',
    prophetName: 'أيوب عليه السلام',
    episodeTitle: 'قصة أيوب عليه السلام',
    order: 12,
    summary: 'الرضا بالبلاء والفرج بعد الصبر.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 11,
  ),
  ProphetStoryAudio(
    id: 'shuayb',
    prophetName: 'شعيب عليه السلام',
    episodeTitle: 'قصة شعيب عليه السلام وأهل مدين',
    order: 13,
    summary: 'الإصلاح الاقتصادي والوفاء بالكيل والميزان.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 12,
  ),
  ProphetStoryAudio(
    id: 'musa',
    prophetName: 'موسى عليه السلام',
    episodeTitle: 'قصة موسى عليه السلام وفرعون',
    order: 14,
    summary: 'الرسالة، المواجهة، والعبور.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 13,
  ),
  ProphetStoryAudio(
    id: 'harun',
    prophetName: 'هارون عليه السلام',
    episodeTitle: 'قصة هارون عليه السلام',
    order: 15,
    summary: 'المؤازرة في الدعوة والحكمة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 14,
  ),
  ProphetStoryAudio(
    id: 'dhul_kifl',
    prophetName: 'ذو الكفل عليه السلام',
    episodeTitle: 'قصة ذي الكفل عليه السلام',
    order: 16,
    summary: 'الوفاء بالعهد والعدل.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 15,
  ),
  ProphetStoryAudio(
    id: 'dawud',
    prophetName: 'داود عليه السلام',
    episodeTitle: 'قصة داود عليه السلام',
    order: 17,
    summary: 'الملك، الزبور، والعبادة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 16,
  ),
  ProphetStoryAudio(
    id: 'sulayman',
    prophetName: 'سليمان عليه السلام',
    episodeTitle: 'قصة سليمان عليه السلام',
    order: 18,
    summary: 'الحكمة، الشكر، والتمكين.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 17,
  ),
  ProphetStoryAudio(
    id: 'ilyas',
    prophetName: 'إلياس عليه السلام',
    episodeTitle: 'قصة إلياس عليه السلام',
    order: 19,
    summary: 'الدعوة إلى توحيد الله وحده.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 18,
  ),
  ProphetStoryAudio(
    id: 'alyasa',
    prophetName: 'اليسع عليه السلام',
    episodeTitle: 'قصة اليسع عليه السلام',
    order: 20,
    summary: 'مواصلة الهداية في بني إسرائيل.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 19,
  ),
  ProphetStoryAudio(
    id: 'yunus',
    prophetName: 'يونس عليه السلام',
    episodeTitle: 'قصة يونس عليه السلام وصاحب الحوت',
    order: 21,
    summary: 'الإنابة والتسبيح في الظلمات.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 20,
  ),
  ProphetStoryAudio(
    id: 'zakariya',
    prophetName: 'زكريا عليه السلام',
    episodeTitle: 'قصة زكريا عليه السلام',
    order: 22,
    summary: 'الدعاء الخفي واليقين في الإجابة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 21,
  ),
  ProphetStoryAudio(
    id: 'yahya',
    prophetName: 'يحيى عليه السلام',
    episodeTitle: 'قصة يحيى عليه السلام',
    order: 23,
    summary: 'الحكمة والزهد والصدق.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 22,
  ),
  ProphetStoryAudio(
    id: 'isa',
    prophetName: 'عيسى عليه السلام',
    episodeTitle: 'قصة عيسى عليه السلام',
    order: 24,
    summary: 'المعجزات، الإنجيل، والرفع.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 23,
  ),
  ProphetStoryAudio(
    id: 'muhammad',
    prophetName: 'محمد ﷺ',
    episodeTitle: 'خاتم الأنبياء والمرسلين ﷺ',
    order: 25,
    summary: 'رسالة الرحمة العامة والكمال.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'سلسلة قصص الأنبياء',
    archiveIdentifier: 'YOUR_ARCHIVE_IDENTIFIER',
    trackIndex: 24,
  ),
];

/// أدوات مساعدة للبحث والتحقق من اكتمال القائمة في الواجهة.
extension ProphetStoriesCatalog on List<ProphetStoryAudio> {
  List<ProphetStoryAudio> sortedByOrder() {
    final copy = [...this];
    copy.sort((a, b) => a.order.compareTo(b.order));
    return copy;
  }

  List<String> missingCanonicalProphets() {
    final existing = map((e) => e.prophetName.trim()).toSet();
    return canonicalProphetNames
        .where((name) => !existing.contains(name))
        .toList();
  }
}
