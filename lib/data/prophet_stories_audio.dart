class ProphetStoryAudio {
  final String id;
  final String prophetName;
  final String episodeTitle;
  final int order;
  final String summary;
  final String narratorName;
  final String sourceName;
  final String audioUrl;
  final String archiveIdentifier;
  final int trackIndex;

  const ProphetStoryAudio({
    required this.id,
    required this.prophetName,
    required this.episodeTitle,
    required this.order,
    required this.summary,
    required this.narratorName,
    required this.sourceName,
    this.audioUrl = '',
    this.archiveIdentifier = 'qasas-anbiya',
    this.trackIndex = 0,
  });

  bool get hasDirectUrl => audioUrl.trim().isNotEmpty;
  bool get hasArchiveSource =>
      archiveIdentifier.trim().isNotEmpty &&
      archiveIdentifier.trim() != 'YOUR_ARCHIVE_IDENTIFIER';
  bool get isPlayable => hasDirectUrl || hasArchiveSource;
}

const List<ProphetStoryAudio> prophetStoriesAudio = [
  ProphetStoryAudio(
    id: 'adam',
    prophetName: 'آدم عليه السلام',
    episodeTitle: 'الحلقة 1 — آدم عليه السلام',
    order: 1,
    summary: 'خلق آدم، الهبوط، والتوبة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 0,
  ),
  ProphetStoryAudio(
    id: 'idris_nuh',
    prophetName: 'إدريس ونوح عليهما السلام',
    episodeTitle: 'الحلقة 2–3 — إدريس ونوح',
    order: 2,
    summary: 'الدعوة، السفينة، والطوفان.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 1,
  ),
  ProphetStoryAudio(
    id: 'hud_salih',
    prophetName: 'هود وصالح عليهما السلام',
    episodeTitle: 'الحلقة 4–5 — عاد وثمود',
    order: 3,
    summary: 'إنذار عاد وثمود وآية الناقة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 2,
  ),
  ProphetStoryAudio(
    id: 'ibrahim',
    prophetName: 'إبراهيم عليه السلام',
    episodeTitle: 'الحلقة 6 — خليل الرحمن',
    order: 4,
    summary: 'التوحيد، النار، وبناء الكعبة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 3,
  ),
  ProphetStoryAudio(
    id: 'lut_shuayb',
    prophetName: 'لوط وشعيب عليهما السلام',
    episodeTitle: 'الحلقة 7–8 — لوط ومدين',
    order: 5,
    summary: 'النجاة من العذاب والوفاء بالكيل.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 4,
  ),
  ProphetStoryAudio(
    id: 'yusuf',
    prophetName: 'يوسف عليه السلام',
    episodeTitle: 'الحلقة 9 — أحسن القصص',
    order: 6,
    summary: 'الابتلاء، الصبر، والتمكين.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 5,
  ),
  ProphetStoryAudio(
    id: 'ayyub_yunus',
    prophetName: 'أيوب ويونس عليهما السلام',
    episodeTitle: 'الحلقة 10–11 — الصبر والإنابة',
    order: 7,
    summary: 'الرضا بالبلاء وتسبيح ذي النون.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 6,
  ),
  ProphetStoryAudio(
    id: 'musa',
    prophetName: 'موسى وهارون عليهما السلام',
    episodeTitle: 'الحلقة 12–15 — موسى وفرعون',
    order: 8,
    summary: 'الرسالة، السحرة، والعبور.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 7,
  ),
  ProphetStoryAudio(
    id: 'dawud_sulayman',
    prophetName: 'داود وسليمان عليهما السلام',
    episodeTitle: 'الحلقة 16–18 — الملك والحكمة',
    order: 9,
    summary: 'الزبور، الشكر، والتمكين.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 8,
  ),
  ProphetStoryAudio(
    id: 'zakariya_yahya_isa',
    prophetName: 'زكريا ويحيى وعيسى عليهم السلام',
    episodeTitle: 'الحلقة 19–22 — البشارة والرفع',
    order: 10,
    summary: 'الدعاء، المعجزات، والرسالة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 9,
  ),
  ProphetStoryAudio(
    id: 'muhammad',
    prophetName: 'محمد ﷺ',
    episodeTitle: 'خاتم الأنبياء والمرسلين ﷺ',
    order: 11,
    summary: 'الرسالة الخاتمة والرحمة المهداة.',
    narratorName: 'الشيخ نبيل العوضي',
    sourceName: 'Archive.org (qasas-anbiya)',
    trackIndex: 10,
  ),
];
