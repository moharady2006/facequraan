class ProphetStoryAudio {
  final String id;
  final String prophetName;
  final String narratorName;
  final String sourceName;
  final String summary;
  final String archiveIdentifier;
  final String audioUrl;

  const ProphetStoryAudio({
    required this.id,
    required this.prophetName,
    required this.narratorName,
    required this.sourceName,
    required this.summary,
    required this.archiveIdentifier,
    required this.audioUrl,
  });
}

const List<ProphetStoryAudio> prophetStoriesAudio = [
  ProphetStoryAudio(
    id: 'adam',
    prophetName: 'قصة آدم عليه السلام',
    narratorName: 'نبيل العوضي',
    sourceName: 'Internet Archive (qasas-anbiya)',
    summary: 'بداية الخلق والابتلاء والتوبة والهداية.',
    archiveIdentifier: 'qasas-anbiya',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'nuh',
    prophetName: 'قصة نوح عليه السلام',
    narratorName: 'نبيل العوضي',
    sourceName: 'Internet Archive (prophets_stories_Nabel-ElAwadde)',
    summary: 'الدعوة الطويلة والصبر وبناء السفينة.',
    archiveIdentifier: 'prophets_stories_Nabel-ElAwadde',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'ibrahim',
    prophetName: 'قصة إبراهيم عليه السلام',
    narratorName: 'نبيل العوضي',
    sourceName: 'Internet Archive (prophets_stories_Nabel-ElAwadde)',
    summary: 'إمام الحنفاء وبناء الكعبة والابتلاءات الكبرى.',
    archiveIdentifier: 'prophets_stories_Nabel-ElAwadde',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'yusuf',
    prophetName: 'قصة يوسف عليه السلام',
    narratorName: 'نبيل العوضي',
    sourceName: 'Internet Archive (prophets_stories_Nabel-ElAwadde)',
    summary: 'أحسن القصص: الصبر والعفة والتمكين والعفو.',
    archiveIdentifier: 'prophets_stories_Nabel-ElAwadde',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'musa',
    prophetName: 'قصة موسى عليه السلام',
    narratorName: 'نبيل العوضي',
    sourceName: 'Internet Archive (prophets_stories_Nabel-ElAwadde)',
    summary: 'مواجهة الطغيان والرسالة والنجاة.',
    archiveIdentifier: 'prophets_stories_Nabel-ElAwadde',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'muhammad',
    prophetName: 'سيرة النبي محمد ﷺ',
    narratorName: 'نبيل العوضي',
    sourceName: 'Internet Archive (prophets_stories_Nabel-ElAwadde)',
    summary: 'خاتم الأنبياء والمرسلين ورحمة للعالمين.',
    archiveIdentifier: 'prophets_stories_Nabel-ElAwadde',
    audioUrl: '',
  ),
];
