class ProphetStoryAudio {
  final String id;
  final String prophetName;
  final String narratorName;
  final String sourceName;
  final String summary;
  final String audioUrl;

  const ProphetStoryAudio({
    required this.id,
    required this.prophetName,
    required this.narratorName,
    required this.sourceName,
    required this.summary,
    required this.audioUrl,
  });
}

const List<ProphetStoryAudio> prophetStoriesAudio = [
  ProphetStoryAudio(
    id: 'adam',
    prophetName: 'قصة آدم عليه السلام',
    narratorName: 'سلسلة قصص الأنبياء',
    sourceName: 'مصدر صوتي موثوق',
    summary: 'بداية الخلق والابتلاء والتوبة والهداية.',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'nuh',
    prophetName: 'قصة نوح عليه السلام',
    narratorName: 'سلسلة قصص الأنبياء',
    sourceName: 'مصدر صوتي موثوق',
    summary: 'الدعوة الطويلة والصبر وبناء السفينة.',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'ibrahim',
    prophetName: 'قصة إبراهيم عليه السلام',
    narratorName: 'سلسلة قصص الأنبياء',
    sourceName: 'مصدر صوتي موثوق',
    summary: 'إمام الحنفاء وبناء الكعبة والابتلاءات الكبرى.',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'yusuf',
    prophetName: 'قصة يوسف عليه السلام',
    narratorName: 'سلسلة قصص الأنبياء',
    sourceName: 'مصدر صوتي موثوق',
    summary: 'أحسن القصص: الصبر والعفة والتمكين والعفو.',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'musa',
    prophetName: 'قصة موسى عليه السلام',
    narratorName: 'سلسلة قصص الأنبياء',
    sourceName: 'مصدر صوتي موثوق',
    summary: 'مواجهة الطغيان والرسالة والنجاة.',
    audioUrl: '',
  ),
  ProphetStoryAudio(
    id: 'muhammad',
    prophetName: 'سيرة النبي محمد ﷺ',
    narratorName: 'سلسلة السيرة النبوية',
    sourceName: 'مصدر صوتي موثوق',
    summary: 'خاتم الأنبياء والمرسلين ورحمة للعالمين.',
    audioUrl: '',
  ),
];
