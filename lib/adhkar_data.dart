class DhikrItem {
  final String title;
  final String countLabel;
  final int targetCount;
  final String text;

  const DhikrItem({
    required this.title,
    required this.countLabel,
    required this.targetCount,
    required this.text,
  });
}

const String khatmQuranDua =
    'اللهم ارحمني بالقرآن واجعله لي إماماً ونوراً وهدىً ورحمةً، اللهم ذكّرني منه ما نسيت وعلّمني منه ما جهلت وارزقني تلاوته آناء الليل وأطراف النهار واجعله لي حجةً يا رب العالمين.';

const List<DhikrItem> morningAdhkar = [
  DhikrItem(
    title: 'سيد الاستغفار',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم أنت ربي لا إله إلا أنت، خلقتني وأنا عبدك، وأنا على عهدك ووعدك ما استطعت، أعوذ بك من شر ما صنعت، أبوء لك بنعمتك عليّ وأبوء بذنبي فاغفر لي فإنه لا يغفر الذنوب إلا أنت.',
  ),
  DhikrItem(
    title: 'الرضا بالله',
    countLabel: '٣ مرات',
    targetCount: 3,
    text: 'رضيت بالله رباً، وبالإسلام ديناً، وبمحمد ﷺ نبياً.',
  ),
];

const List<DhikrItem> eveningAdhkar = [
  DhikrItem(
    title: 'أمسينا وأمسى الملك لله',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'أمسينا وأمسى الملك لله والحمد لله، لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير.',
  ),
  DhikrItem(
    title: 'الاستعاذة بكلمات الله',
    countLabel: '٣ مرات',
    targetCount: 3,
    text: 'أعوذ بكلمات الله التامات من شر ما خلق.',
  ),
];

const List<DhikrItem> prayerAdhkar = [
  DhikrItem(
    title: 'الاستغفار والسلام',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'أستغفر الله (٣)، اللهم أنت السلام ومنك السلام، تباركت يا ذا الجلال والإكرام.',
  ),
  DhikrItem(
    title: 'التسبيح والتحميد والتكبير',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'سبحان الله (٣٣)، والحمد لله (٣٣)، والله أكبر (٣٣)، ثم تمام المائة: لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير.',
  ),
];

const List<DhikrItem> travelAdhkar = [
  DhikrItem(
    title: 'دعاء السفر',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'الله أكبر، الله أكبر، الله أكبر، سبحان الذي سخر لنا هذا وما كنا له مقرنين وإنا إلى ربنا لمنقلبون، اللهم إنا نسألك في سفرنا هذا البر والتقوى ومن العمل ما ترضى.',
  ),
];

const List<DhikrItem> rideAdhkar = [
  DhikrItem(
    title: 'ذكر الركوب والتسبيح',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'بسم الله، الحمد لله، سبحان الذي سخر لنا هذا وما كنا له مقرنين وإنا إلى ربنا لمنقلبون، الحمد لله (٣)، الله أكبر (٣)، سبحانك اللهم إني ظلمت نفسي فاغفر لي فإنه لا يغفر الذنوب إلا أنت.',
  ),
];

const List<DhikrItem> leaveHomeAdhkar = [
  DhikrItem(
    title: 'دعاء الخروج من المنزل',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text: 'بسم الله، توكلت على الله، ولا حول ولا قوة إلا بالله.',
  ),
  DhikrItem(
    title: 'الاستعاذة عند الخروج',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'اللهم إني أعوذ بك أن أضل أو أضل، أو أزل أو أزل، أو أظلم أو أظلم، أو أجهل أو يجهل عليّ.',
  ),
];

const List<DhikrItem> enterHomeAdhkar = [
  DhikrItem(
    title: 'دعاء دخول المنزل',
    countLabel: 'مرة واحدة',
    targetCount: 1,
    text:
        'بسم الله ولجنا، وبسم الله خرجنا، وعلى الله ربنا توكلنا، ثم السلام على أهل البيت.',
  ),
];
