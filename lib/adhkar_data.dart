class DhikrItem {
  final String title;
  final String countLabel;
  final int targetCount;
  final String text;
  final String sourceRef;

  const DhikrItem({
    required this.title,
    required this.countLabel,
    required this.targetCount,
    required this.text,
    this.sourceRef = 'حصن المسلم',
  });
}

final List<DhikrItem> morningAdhkar = [
  const DhikrItem(
    title: 'آية الكرسي',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'تُقرأ آية الكرسي من سورة البقرة (أضف النص الكامل من مصحفك المعتمد).',
    sourceRef: 'البقرة: 255 • حصن المسلم',
  ),
  const DhikrItem(
    title: 'المعوذات والإخلاص',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'قراءة سورة الإخلاص والفلق والناس.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'أصبحنا وأصبح الملك لله',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'ذكر الصباح المأثور في شكر الله وتفويض الأمر إليه.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'سيد الاستغفار',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'دعاء سيد الاستغفار الوارد في الصحيح.',
    sourceRef: 'صحيح البخاري • حصن المسلم',
  ),
  const DhikrItem(
    title: 'رضيت بالله رباً',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'الرضا بالله رباً وبالإسلام ديناً وبمحمد ﷺ نبياً.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'العافية في الدنيا والآخرة',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'سؤال الله العفو والعافية في الدين والدنيا والآخرة.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'بسم الله الذي لا يضر',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'التعوذ باسم الله من كل ما يضر في الأرض والسماء.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'يا حي يا قيوم',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'الاستغاثة برحمة الله وإصلاح الشأن كله.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'دعاء العلم والرزق والعمل',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'سؤال الله علماً نافعاً ورزقاً طيباً وعملاً متقبلاً.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'التسبيح والتحميد والتهليل',
    countLabel: '100 مرة',
    targetCount: 100,
    text: 'سبحان الله وبحمده، ولا إله إلا الله وحده لا شريك له.',
    sourceRef: 'حصن المسلم',
  ),
];

final List<DhikrItem> eveningAdhkar = [
  const DhikrItem(
    title: 'آية الكرسي',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'تُقرأ آية الكرسي من سورة البقرة.',
    sourceRef: 'البقرة: 255 • حصن المسلم',
  ),
  const DhikrItem(
    title: 'المعوذات والإخلاص',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'قراءة سورة الإخلاص والفلق والناس.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'أمسينا وأمسى الملك لله',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'ذكر المساء المقابل لذكر الصباح بصيغة المساء.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'سيد الاستغفار',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'دعاء سيد الاستغفار في المساء.',
    sourceRef: 'صحيح البخاري • حصن المسلم',
  ),
  const DhikrItem(
    title: 'أعوذ بكلمات الله التامات',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'الاستعاذة بكلمات الله التامات من شر ما خلق.',
    sourceRef: 'صحيح مسلم • حصن المسلم',
  ),
  const DhikrItem(
    title: 'بسم الله الذي لا يضر',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'التعوذ باسم الله مساءً.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'رضيت بالله رباً',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'الرضا بالله وبالإسلام وبالنبي ﷺ مساءً.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'اللهم بك أمسينا',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'صيغة المساء: وبك نحيا وبك نموت وإليك المصير.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'التسبيح والتحميد والتهليل',
    countLabel: '100 مرة',
    targetCount: 100,
    text: 'سبحان الله وبحمده في المساء.',
    sourceRef: 'حصن المسلم',
  ),
];

final List<DhikrItem> prayerAdhkar = [
  const DhikrItem(
    title: 'الاستغفار عقب الصلاة',
    countLabel: '3 مرات',
    targetCount: 3,
    text: 'أستغفر الله، ثم اللهم أنت السلام ومنك السلام.',
    sourceRef: 'حصن المسلم',
  ),
  const DhikrItem(
    title: 'التسبيح والتحميد والتكبير',
    countLabel: '33 مرة',
    targetCount: 33,
    text: 'سبحان الله، والحمد لله، والله أكبر.',
    sourceRef: 'حصن المسلم',
  ),
];

final List<DhikrItem> rideAdhkar = [
  const DhikrItem(
    title: 'دعاء الركوب',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'بسم الله، الحمد لله، سبحان الذي سخر لنا هذا.',
    sourceRef: 'حصن المسلم',
  ),
];

final List<DhikrItem> leaveHomeAdhkar = [
  const DhikrItem(
    title: 'دعاء الخروج من المنزل',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'بسم الله، توكلت على الله، ولا حول ولا قوة إلا بالله.',
    sourceRef: 'حصن المسلم',
  ),
];

final List<DhikrItem> enterHomeAdhkar = [
  const DhikrItem(
    title: 'دعاء دخول المنزل',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'بسم الله ولجنا، وبسم الله خرجنا، وعلى ربنا توكلنا.',
    sourceRef: 'حصن المسلم',
  ),
];
