class DhikrItem {
  final String title;
  final String text;
  final String countLabel;
  final int targetCount;

  const DhikrItem({
    required this.title,
    required this.text,
    required this.countLabel,
    required this.targetCount,
  });
}

const List<DhikrItem> morningAdhkar = [
  DhikrItem(
    title: 'سيد الاستغفار',
    text: 'اللهم أنت ربي لا إله إلا أنت، خلقتني وأنا عبدك، وأنا على عهدك ووعدك ما استطعت، أعوذ بك من شر ما صنعت، أبوء لك بنعمتك علي، وأبوء بذنبي فاغفر لي فإنه لا يغفر الذنوب إلا أنت.',
    countLabel: 'مرة واحدة',
    targetCount: 1,
  ),
  DhikrItem(
    title: 'الرضى بالله',
    text: 'رضيت بالله رباً، وبالإسلام ديناً، وبمحمد ﷺ نبياً.',
    countLabel: '3 مرات',
    targetCount: 3,
  ),
];

const List<DhikrItem> eveningAdhkar = [
  DhikrItem(
    title: 'أمسينا وأمسى الملك لله',
    text: 'أمسينا وأمسى الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير.',
    countLabel: 'مرة واحدة',
    targetCount: 1,
  ),
  DhikrItem(
    title: 'التعوذ بكلمات الله',
    text: 'أعوذ بكلمات الله التامات من شر ما خلق.',
    countLabel: '3 مرات',
    targetCount: 3,
  ),
];

const List<DhikrItem> prayerAdhkar = [
  DhikrItem(
    title: 'الاستغفار والسلام',
    text: 'أستغفر الله، أستغفر الله، أستغفر الله. اللهم أنت السلام ومنك السلام، تباركت يا ذا الجلال والإكرام.',
    countLabel: 'مرة واحدة',
    targetCount: 1,
  ),
  DhikrItem(
    title: 'التسبيح والتحميد والتكبير',
    text: 'سبحان الله، والحمد لله، والله أكبر.',
    countLabel: '33 مرة لكل منها',
    targetCount: 33,
  ),
];

const List<DhikrItem> rideAdhkar = [
  DhikrItem(
    title: 'دعاء الركوب',
    text: 'بسم الله، الحمد لله، سبحان الذي سخر لنا هذا وما كنا له مقرنين، وإنا إلى ربنا لمنقلبون. الحمد لله، الحمد لله، الحمد لله، والله أكبر، والله أكبر، والله أكبر.',
    countLabel: 'مرة واحدة',
    targetCount: 1,
  ),
];

const List<DhikrItem> leaveHomeAdhkar = [
  DhikrItem(
    title: 'دعاء الخروج من المنزل',
    text: 'بسم الله، توكلت على الله، ولا حول ولا قوة إلا بالله.',
    countLabel: 'مرة واحدة',
    targetCount: 1,
  ),
];

const List<DhikrItem> enterHomeAdhkar = [
  DhikrItem(
    title: 'دعاء دخول المنزل',
    text: 'بسم الله ولجنا، وبسم الله خرجنا، وعلى ربنا توكلنا.',
    countLabel: 'مرة واحدة',
    targetCount: 1,
  ),
];
