/// بيانات تعلّم الصلاة، منقولة حرفياً من النموذج الأولي الذي راجعه
/// المستخدم (15 خطوة لركعتين، 18 ركناً موسّعاً، 6 أمور قبل الصلاة،
/// 6 أخطاء شائعة، وملخص من 9 نقاط).
///
/// كل البيانات محلية 100% (لا شبكة ولا ملفات خارجية) لتعمل الميزة
/// أوفلاين مثل باقي التطبيق. تفاصيل الحركة مطابقة للنموذج: رفع
/// اليدين حتى الإبهامين عند شحمتي الأذنين، اليمنى فوق اليسرى على
/// الصدر، الظهر شبه أفقي والرأس بمستواه في الركوع، الكفان قابضتان
/// على الركبتين، النزول للسجود بالركبتين ثم اليدين ثم الجبهة
/// والأنف، السجود على الأعضاء السبعة مع رفع المرفقين، الجلوس
/// افتراشاً، والإشارة بالسبابة في التشهد، والتسليم يميناً ثم يساراً.
///
/// تنبيه النطاق: النموذج يعلّم صلاة من ركعتين (مثل الفجر)؛ لا
/// يحتوي تشهداً أوسط ولا توركاً لصلاة ثلاث أو أربع ركعات.

/// وضعية الجسم في العرض المتحرك (منظر جانبي، المصلي متجه لليمين).
///
/// الزوايا بالدرجات وتُقاس من الوضع المستقيم:
/// * [hipHeight]: ارتفاع الورك عن الأرض كنسبة من طول الجسم
///   (0.66 وقوف، 0.30 جلوس، 0.18 سجود).
/// * [torsoLeanDeg]: ميل الجذع للأمام (0 قائم، ~78 ركوع، ~82 سجود).
/// * [headDeg]: ميل الرأس بالنسبة للجذع.
/// * [shoulderDeg]: اتجاه العضد من الوضع المتدلي (0 للأسفل،
///   90 للأمام أفقياً، 170 مرفوع للأعلى عند الأذنين).
/// * [elbowDeg]: ثني المرفق (يُضاف لاتجاه العضد).
/// * [thighDeg]: اتجاه الفخذ من الوضع المتدلي (0 للأسفل، 90 للأمام).
/// * [kneeDeg]: ثني الركبة (يُطرح من اتجاه الفخذ للساق).
/// * [headTurn]: التفات الرأس في التسليم (1 يميناً، -1 يساراً، 0 للأمام).
class PrayerPose {
  const PrayerPose({
    required this.hipHeight,
    required this.torsoLeanDeg,
    required this.headDeg,
    required this.shoulderDeg,
    required this.elbowDeg,
    required this.thighDeg,
    required this.kneeDeg,
    this.headTurn = 0,
  });

  final double hipHeight;
  final double torsoLeanDeg;
  final double headDeg;
  final double shoulderDeg;
  final double elbowDeg;
  final double thighDeg;
  final double kneeDeg;
  final double headTurn;

  static PrayerPose lerp(PrayerPose a, PrayerPose b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return PrayerPose(
      hipHeight: l(a.hipHeight, b.hipHeight),
      torsoLeanDeg: l(a.torsoLeanDeg, b.torsoLeanDeg),
      headDeg: l(a.headDeg, b.headDeg),
      shoulderDeg: l(a.shoulderDeg, b.shoulderDeg),
      elbowDeg: l(a.elbowDeg, b.elbowDeg),
      thighDeg: l(a.thighDeg, b.thighDeg),
      kneeDeg: l(a.kneeDeg, b.kneeDeg),
      headTurn: l(a.headTurn, b.headTurn),
    );
  }

  static const PrayerPose standing = PrayerPose(
    hipHeight: 0.66,
    torsoLeanDeg: 0,
    headDeg: 0,
    shoulderDeg: 8,
    elbowDeg: 6,
    thighDeg: 0,
    kneeDeg: 0,
  );

  static const PrayerPose takbir = PrayerPose(
    hipHeight: 0.66,
    torsoLeanDeg: 0,
    headDeg: -4,
    shoulderDeg: 168,
    elbowDeg: 12,
    thighDeg: 0,
    kneeDeg: 0,
  );

  /// اليمنى فوق اليسرى على الصدر.
  static const PrayerPose foldedHands = PrayerPose(
    hipHeight: 0.66,
    torsoLeanDeg: 2,
    headDeg: 8,
    shoulderDeg: 28,
    elbowDeg: 78,
    thighDeg: 0,
    kneeDeg: 0,
  );

  /// الانحناء إلى الركوع (وسط الطريق).
  static const PrayerPose rukuBend = PrayerPose(
    hipHeight: 0.64,
    torsoLeanDeg: 42,
    headDeg: -35,
    shoulderDeg: 90,
    elbowDeg: 10,
    thighDeg: 2,
    kneeDeg: 4,
  );

  /// الركوع: الظهر مستوٍ واليدان على الركبتين.
  static const PrayerPose ruku = PrayerPose(
    hipHeight: 0.62,
    torsoLeanDeg: 78,
    headDeg: -70,
    shoulderDeg: 118,
    elbowDeg: 4,
    thighDeg: 4,
    kneeDeg: 6,
  );

  /// الهويّ إلى السجود (وسط الطريق: الركبتان أولاً).
  static const PrayerPose sujudDescent = PrayerPose(
    hipHeight: 0.38,
    torsoLeanDeg: 55,
    headDeg: -30,
    shoulderDeg: 80,
    elbowDeg: 30,
    thighDeg: 45,
    kneeDeg: 70,
  );

  /// السجود على الأعضاء السبعة: الجبهة والأنف، الكفان،
  /// الركبتان، وأطراف القدمين.
  static const PrayerPose sujud = PrayerPose(
    hipHeight: 0.20,
    torsoLeanDeg: 82,
    headDeg: -40,
    shoulderDeg: 150,
    elbowDeg: 55,
    thighDeg: 28,
    kneeDeg: 95,
  );

  /// الجلوس بين السجدتين وعند التشهد (افتراش).
  static const PrayerPose sitting = PrayerPose(
    hipHeight: 0.30,
    torsoLeanDeg: 4,
    headDeg: 2,
    shoulderDeg: 42,
    elbowDeg: 18,
    thighDeg: 88,
    kneeDeg: 88,
  );

  static const PrayerPose salam = PrayerPose(
    hipHeight: 0.30,
    torsoLeanDeg: 4,
    headDeg: 2,
    shoulderDeg: 42,
    elbowDeg: 18,
    thighDeg: 88,
    kneeDeg: 88,
    headTurn: 1,
  );
}

/// خطوة واحدة في العرض المتحرك لتعليم الصلاة.
class PrayerStep {
  const PrayerStep({
    required this.id,
    required this.title,
    required this.group,
    required this.rakah,
    required this.startFraction,
    required this.endFraction,
    required this.pillar,
    required this.description,
    required this.dhikr,
    required this.tip,
    required this.pose,
    this.highlights = const <String>[],
    this.holdSeconds = 4,
  });

  /// معرّف ثابت يُستخدم للتحقق من وجود الخطوة داخل الـ APK.
  final String id;

  /// عنوان الخطوة.
  final String title;

  /// مجموعة الخطوة (القيام، الركوع، السجود، التشهد).
  final String group;

  /// رقم الركعة (1 أو 2).
  final int rakah;

  /// بداية الخطوة ونهايتها كنسبة من مدة الدرس الكاملة (0..1)،
  /// مطابقة للخط الزمني في النموذج الأولي.
  final double startFraction;
  final double endFraction;

  /// الركن المرتبط بهذه الخطوة.
  final String pillar;

  /// شرح قصير لما يفعله المصلي.
  final String description;

  /// ما يُقال في هذه الخطوة.
  final String dhikr;

  /// خطأ شائع يجب تجنبه.
  final String tip;

  /// وضعية الجسم في هذه الخطوة.
  final PrayerPose pose;

  /// أجزاء الجسم المُبرزة في هذه الخطوة (مثلاً الأعضاء السبعة).
  final List<String> highlights;

  /// مدة التوقف على الخطوة عند التشغيل التلقائي.
  final int holdSeconds;
}

/// أحد أركان الصلاة في القائمة التعليمية الموسّعة (18 ركناً).
class PrayerPillar {
  const PrayerPillar({
    required this.number,
    required this.title,
    required this.explanation,
    required this.stepId,
  });

  final int number;
  final String title;
  final String explanation;

  /// الخطوة المرتبطة في العرض المتحرك.
  final String stepId;
}

/// أمر من الأمور الستة قبل الصلاة.
class PrePrayerItem {
  const PrePrayerItem({required this.title, required this.detail});
  final String title;
  final String detail;
}

/// خطأ شائع في الصلاة مع تصحيحه.
class PrayerMistake {
  const PrayerMistake({required this.mistake, required this.correction});
  final String mistake;
  final String correction;
}

/// خطوات العرض المتحرك بالترتيب، من تكبيرة الإحرام إلى التسليم.
/// 15 خطوة لركعتين، مطابقة للنموذج الأولي.
const List<PrayerStep> prayerSteps = <PrayerStep>[
  PrayerStep(
    id: 'takbir',
    title: 'تكبيرة الإحرام',
    group: 'القيام',
    rakah: 1,
    startFraction: 0.000,
    endFraction: 0.055,
    pillar: 'تكبيرة الإحرام',
    description:
        'قف مستقبلاً القبلة، وانوِ الصلاة بقلبك دون التلفظ بالنية، '
        'وارفع يديك حتى يكون إبهاماك عند شحمتي أذنيك وباطن الكفين '
        'إلى القبلة، ثم كبّر «الله أكبر». قدماك متوازيتان، وجسمك '
        'مستقيم، ونظرك إلى موضع سجودك.',
    dhikr: 'الله أكبر',
    tip: 'ارفع يديك مع التكبيرة في نفس اللحظة، لا قبلها ولا بعدها.',
    pose: PrayerPose.takbir,
    highlights: <String>['الإبهامان عند شحمتي الأذنين'],
  ),
  PrayerStep(
    id: 'folded-hands',
    title: 'وضع اليدين على الصدر ودعاء الاستفتاح',
    group: 'القيام',
    rakah: 1,
    startFraction: 0.055,
    endFraction: 0.105,
    pillar: 'تكبيرة الإحرام',
    description:
        'ضع يدك اليمنى فوق يدك اليسرى على صدرك: كف اليمنى على ظهر '
        'كف اليسرى ورسغها وساعدها، ونظرك إلى موضع سجودك، ثم اقرأ '
        'دعاء الاستفتاح سراً.',
    dhikr:
        'سُبْحَانَكَ اللَّهُمَّ وَبِحَمْدِكَ، وَتَبَارَكَ اسْمُكَ، وَتَعَالَى جَدُّكَ، وَلَا إِلَهَ غَيْرُكَ',
    tip: 'لا تُرسل يديك إلى جنبيك؛ السنة وضعهما على الصدر.',
    pose: PrayerPose.foldedHands,
    highlights: <String>['اليمنى فوق اليسرى'],
  ),
  PrayerStep(
    id: 'fatiha',
    title: 'قراءة الفاتحة وسورة بعدها',
    group: 'القيام',
    rakah: 1,
    startFraction: 0.105,
    endFraction: 0.165,
    pillar: 'قراءة الفاتحة في كل ركعة',
    description:
        'استعذ بالله سراً، ثم اقرأ سورة الفاتحة كاملة آية آية ثم قل '
        '«آمين»، وبعدها ما تيسر من القرآن مثل سورة الإخلاص. '
        'الفاتحة ركن في كل ركعة لا تصح الصلاة بدونها.',
    dhikr: 'بسم الله الرحمن الرحيم، الحمد لله رب العالمين… ثم سورة قصيرة',
    tip: 'لا تستعجل في القراءة؛ اقرأها بتأنٍّ وتدبر.',
    pose: PrayerPose.foldedHands,
    highlights: <String>['الفاتحة ركن في كل ركعة'],
  ),
  PrayerStep(
    id: 'ruku-bend',
    title: 'التكبير والانحناء إلى الركوع',
    group: 'الركوع',
    rakah: 1,
    startFraction: 0.165,
    endFraction: 0.225,
    pillar: 'الركوع في كل ركعة',
    description:
        'ارفع يديك إلى أذنيك مع التكبير مرة أخرى، ثم انحنِ من وسطك '
        'حتى يقترب ظهرك من الأفقي، ورأسك بمستوى ظهرك، ونظرك إلى '
        'موضع سجودك.',
    dhikr: 'الله أكبر',
    tip: 'انحنِ من الوسط لا من الرقبة؛ رأسك على مستوى ظهرك.',
    pose: PrayerPose.rukuBend,
    highlights: <String>['التكبير مع رفع اليدين'],
  ),
  PrayerStep(
    id: 'ruku-hands',
    title: 'وضع اليدين على الركبتين',
    group: 'الركوع',
    rakah: 1,
    startFraction: 0.225,
    endFraction: 0.270,
    pillar: 'الركوع في كل ركعة',
    description:
        'ضع كفيك على ركبتيك كاملتين، وفرّج بين أصابعك واقبض بهما على '
        'ركبتيك، وباعد مرفقيك عن جنبيك، وساقاك مستقيمتان، وظهرك مستوٍ.',
    dhikr: 'سبحان ربي العظيم',
    tip: 'الخطأ الشائع: تدلي اليدين أو وضعهما على الفخذين؛ الكفان على الركبتين.',
    pose: PrayerPose.ruku,
    highlights: <String>['الكفان على الركبتين', 'الظهر مستوٍ'],
  ),
  PrayerStep(
    id: 'ruku-stillness',
    title: 'الثبات والطمأنينة وذكر الركوع',
    group: 'الركوع',
    rakah: 1,
    startFraction: 0.270,
    endFraction: 0.370,
    pillar: 'الطمأنينة في جميع الأركان',
    description:
        'اثبت في الركوع واطمئن تماماً قبل أن ترفع، وقل ذكر الركوع '
        'ثلاث مرات. الطمأنينة ركن؛ فالصلاة السريعة بلا طمأنينة لا تصح.',
    dhikr: 'سبحان ربي العظيم (ثلاث مرات)',
    tip: 'الخطأ الشائع: العجلة والنقر كالديك؛ اثبت حتى تطمئن.',
    pose: PrayerPose.ruku,
    highlights: <String>['الطمأنينة', 'ثلاث مرات'],
    holdSeconds: 6,
  ),
  PrayerStep(
    id: 'rise-ruku',
    title: 'الرفع من الركوع',
    group: 'القيام بعد الركوع',
    rakah: 1,
    startFraction: 0.370,
    endFraction: 0.425,
    pillar: 'الرفع من الركوع',
    description:
        'ارفع من الركوع ببطء وأنت تقول «سمع الله لمن حمده» أثناء الرفع.',
    dhikr: 'سمع الله لمن حمده',
    tip: 'قل الذكر أثناء الرفع لا بعد أن تعتدل.',
    pose: PrayerPose.standing,
    highlights: <String>['الرفع ببطء'],
  ),
  PrayerStep(
    id: 'standing-after-ruku',
    title: 'الاعتدال والطمأنينة قائماً',
    group: 'القيام بعد الركوع',
    rakah: 1,
    startFraction: 0.425,
    endFraction: 0.475,
    pillar: 'الاعتدال قائماً مطمئناً بعد الركوع',
    description:
        'قف معتدلاً تماماً، واطمئن قائماً، وترجع يداك إلى الصدر '
        'اليمنى فوق اليسرى، وقل «ربنا ولك الحمد»، وابقَ ساكناً قبل السجود.',
    dhikr: 'ربنا ولك الحمد',
    tip: 'لا تنزل للسجود قبل أن تعتدل قائماً وتطمئن.',
    pose: PrayerPose.foldedHands,
    highlights: <String>['الاعتدال', 'الطمأنينة'],
  ),
  PrayerStep(
    id: 'sujud-descent',
    title: 'التكبير والهويّ إلى السجود',
    group: 'السجود',
    rakah: 1,
    startFraction: 0.475,
    endFraction: 0.545,
    pillar: 'السجود الأول على الأعضاء السبعة',
    description:
        'كبّر وانزل إلى السجود بالترتيب: الركبتان أولاً، ثم اليدان، '
        'ثم الجبهة والأنف. أصابع اليدين والقدمين إلى جهة القبلة.',
    dhikr: 'الله أكبر',
    tip: 'الخطأ الشائع: النزول باليدين قبل الركبتين كالبعير؛ الركبتان أولاً.',
    pose: PrayerPose.sujudDescent,
    highlights: <String>['الركبتان ثم اليدان ثم الجبهة'],
  ),
  PrayerStep(
    id: 'sujud',
    title: 'السجود على الأعضاء السبعة وذكره',
    group: 'السجود',
    rakah: 1,
    startFraction: 0.545,
    endFraction: 0.660,
    pillar: 'السجود الأول على الأعضاء السبعة',
    description:
        'اسجد على الأعضاء السبعة: الجبهة مع الأنف، والكفان، '
        'والركبتان، وأطراف القدمين. كفاك مبسوطتان حذو منكبيك '
        'وأصابعك مضمومة إلى القبلة، وركبتاك على الأرض، وأطراف '
        'قدميك مثنية إلى القبلة، ومرفقاك مرفوعان عن الأرض وبعيدان '
        'عن جنبيك.',
    dhikr: 'سبحان ربي الأعلى (ثلاث مرات)',
    tip: 'الخطأ الشائع: بسط الذراعين على الأرض؛ ارفع مرفقيك عن الأرض.',
    pose: PrayerPose.sujud,
    highlights: <String>[
      'الجبهة والأنف',
      'الكفان',
      'الركبتان',
      'أطراف القدمين',
    ],
    holdSeconds: 6,
  ),
  PrayerStep(
    id: 'sit-between',
    title: 'الرفع من السجود والجلوس بين السجدتين',
    group: 'الجلوس',
    rakah: 1,
    startFraction: 0.660,
    endFraction: 0.755,
    pillar: 'الجلوس بين السجدتين مطمئناً',
    description:
        'ارفع من السجود مع التكبير، واجلس افتراشاً: تجلس على رجلك '
        'اليسرى المبسوطة، وتنصب اليمنى على أطراف أصابعها إلى القبلة، '
        'وتضع يديك على فخذيك، وتدعو حتى تطمئن جالساً.',
    dhikr: 'رب اغفر لي وارحمني واهدني وارزقني وعافني واجبرني',
    tip: 'لا تستعجل؛ اجلس حتى تطمئن جالساً قبل السجدة الثانية.',
    pose: PrayerPose.sitting,
    highlights: <String>['الافتراش', 'الطمأنينة'],
  ),
  PrayerStep(
    id: 'sujud-2',
    title: 'السجدة الثانية',
    group: 'السجود',
    rakah: 1,
    startFraction: 0.755,
    endFraction: 0.845,
    pillar: 'السجدة الثانية على الأعضاء السبعة',
    description:
        'اسجد السجدة الثانية مثل الأولى تماماً، على الأعضاء السبعة، '
        'وقل ذكر السجود ثلاث مرات؛ بانتهائها تنتهي الركعة الأولى.',
    dhikr: 'سبحان ربي الأعلى (ثلاث مرات)',
    tip: 'السجدة الثانية ركن مستقل مثل الأولى، لا تُختصر.',
    pose: PrayerPose.sujud,
    highlights: <String>[
      'الجبهة والأنف',
      'الكفان',
      'الركبتان',
      'أطراف القدمين',
    ],
    holdSeconds: 5,
  ),
  PrayerStep(
    id: 'rise-second',
    title: 'القيام إلى الركعة الثانية',
    group: 'القيام',
    rakah: 2,
    startFraction: 0.845,
    endFraction: 0.895,
    pillar: 'القيام إلى الركعة الثانية',
    description:
        'قم إلى الركعة الثانية مع التكبير، مستعيناً بيديك إن احتجت، '
        'والركعة الثانية مثل الأولى تماماً: الفاتحة وسورة، ثم الركوع '
        'والسجدتان.',
    dhikr: 'الله أكبر',
    tip: 'الركعة الثانية تكرار للأولى بنفس الترتيب.',
    pose: PrayerPose.standing,
    highlights: <String>['الركعة الثانية مثل الأولى'],
  ),
  PrayerStep(
    id: 'tashahhud',
    title: 'الجلوس للتشهد الأخير والصلاة على النبي ﷺ',
    group: 'التشهد',
    rakah: 2,
    startFraction: 0.895,
    endFraction: 0.955,
    pillar: 'التشهد الأخير',
    description:
        'بعد سجدتي الركعة الثانية اجلس للتشهد (في صلاة الركعتين '
        'تجلس افتراشاً): يدك اليسرى على فخذك اليسرى، واليمنى على '
        'فخذك اليمنى بأصابع مقبوضة وسبابة مشيرة، ونظرك إلى سبابتك. '
        'اقرأ التشهد كاملاً ثم الصلاة الإبراهيمية، ثم ادعُ بما شئت.',
    dhikr:
        'التحيات لله والصلوات والطيبات… أشهد أن لا إله إلا الله وأشهد أن محمداً عبده ورسوله، اللهم صلِّ على محمد وعلى آل محمد…',
    tip: 'أشِر بالسبابة عند «أشهد أن لا إله إلا الله» ولا تحركها كثيراً.',
    pose: PrayerPose.sitting,
    highlights: <String>['الإشارة بالسبابة'],
    holdSeconds: 6,
  ),
  PrayerStep(
    id: 'salam',
    title: 'التسليم',
    group: 'التشهد',
    rakah: 2,
    startFraction: 0.955,
    endFraction: 1.0,
    pillar: 'التسليم',
    description:
        'سلّم عن يمينك حتى يُرى بياض خدك قائلاً «السلام عليكم ورحمة '
        'الله»، ثم عن يسارك كذلك. بهذا تخرج من الصلاة.',
    dhikr: 'السلام عليكم ورحمة الله، السلام عليكم ورحمة الله',
    tip: 'سلّم يميناً أولاً ثم يساراً، والتفت التفاتاً واضحاً.',
    pose: PrayerPose.salam,
    highlights: <String>['التسليم يميناً', 'ثم يساراً'],
  ),
];

/// أركان الصلاة في القائمة التعليمية الموسّعة (18 ركناً) مع ربط كل
/// ركن بخطوته في العرض المتحرك. الركن جزء من الصلاة لا تصح بدونه
/// إذا تُرك عمداً أو سهواً.
const List<PrayerPillar> prayerPillars = <PrayerPillar>[
  PrayerPillar(
    number: 1,
    title: 'القيام مع القدرة',
    explanation: 'تقوم في صلاة الفريضة إن كنت قادراً؛ ومن عجز صلى قاعداً.',
    stepId: 'takbir',
  ),
  PrayerPillar(
    number: 2,
    title: 'تكبيرة الإحرام',
    explanation: 'تقول «الله أكبر» رافعاً يديك إلى أذنيك؛ بها تدخل في الصلاة.',
    stepId: 'takbir',
  ),
  PrayerPillar(
    number: 3,
    title: 'قراءة الفاتحة في كل ركعة',
    explanation: 'تقرأ الفاتحة كاملة في كل ركعة؛ ولا تصح الصلاة بدونها.',
    stepId: 'fatiha',
  ),
  PrayerPillar(
    number: 4,
    title: 'الركوع في كل ركعة',
    explanation: 'تنحني حتى يستوي ظهرك وتضع يديك على ركبتيك.',
    stepId: 'ruku-hands',
  ),
  PrayerPillar(
    number: 5,
    title: 'الرفع من الركوع',
    explanation: 'ترفع من الركوع قائلاً «سمع الله لمن حمده».',
    stepId: 'rise-ruku',
  ),
  PrayerPillar(
    number: 6,
    title: 'الاعتدال قائماً مطمئناً بعد الركوع',
    explanation: 'تعتدل قائماً وتطمئن قبل أن تنزل للسجود.',
    stepId: 'standing-after-ruku',
  ),
  PrayerPillar(
    number: 7,
    title: 'السجود الأول على الأعضاء السبعة',
    explanation: 'تسجد على الجبهة والأنف والكفين والركبتين وأطراف القدمين.',
    stepId: 'sujud',
  ),
  PrayerPillar(
    number: 8,
    title: 'الرفع من السجود',
    explanation: 'ترفع من السجود إلى الجلوس بين السجدتين.',
    stepId: 'sit-between',
  ),
  PrayerPillar(
    number: 9,
    title: 'الجلوس بين السجدتين مطمئناً',
    explanation: 'تجلس مطمئناً بين السجدتين وتقول «رب اغفر لي».',
    stepId: 'sit-between',
  ),
  PrayerPillar(
    number: 10,
    title: 'السجدة الثانية على الأعضاء السبعة',
    explanation: 'تسجد السجدة الثانية مثل الأولى تماماً على الأعضاء السبعة.',
    stepId: 'sujud-2',
  ),
  PrayerPillar(
    number: 11,
    title: 'القيام إلى الركعة الثانية',
    explanation: 'تقوم إلى الركعة الثانية مع التكبير؛ وهي مثل الأولى.',
    stepId: 'rise-second',
  ),
  PrayerPillar(
    number: 12,
    title: 'التشهد الأخير',
    explanation: 'تجلس وتقرأ التشهد كاملاً في آخر الصلاة.',
    stepId: 'tashahhud',
  ),
  PrayerPillar(
    number: 13,
    title: 'الجلوس للتشهد الأخير',
    explanation: 'تجلس جلسة التشهد الأخير وتشير بالسبابة عند الشهادتين.',
    stepId: 'tashahhud',
  ),
  PrayerPillar(
    number: 14,
    title: 'الصلاة على النبي ﷺ في التشهد الأخير',
    explanation: 'تصلي على النبي ﷺ بالصيغة الإبراهيمية بعد التشهد.',
    stepId: 'tashahhud',
  ),
  PrayerPillar(
    number: 15,
    title: 'التسليمة الأولى — إلى اليمين',
    explanation: 'تسلّم عن يمينك: «السلام عليكم ورحمة الله».',
    stepId: 'salam',
  ),
  PrayerPillar(
    number: 16,
    title: 'التسليمة الثانية — إلى اليسار',
    explanation: 'تسلّم عن يسارك: «السلام عليكم ورحمة الله».',
    stepId: 'salam',
  ),
  PrayerPillar(
    number: 17,
    title: 'الطمأنينة في جميع الأركان',
    explanation: 'تطمئن في كل ركن؛ فالصلاة السريعة بلا طمأنينة لا تصح.',
    stepId: 'ruku-stillness',
  ),
  PrayerPillar(
    number: 18,
    title: 'ترتيب الأركان دون تقديم أو تأخير',
    explanation: 'تؤدي الأركان بترتيبها كما وردت؛ فتقديم ركن على آخر يبطل الصلاة.',
    stepId: 'takbir',
  ),
];

/// الأمور الستة قبل الصلاة.
const List<PrePrayerItem> prePrayerItems = <PrePrayerItem>[
  PrePrayerItem(
    title: 'الطهارة والوضوء',
    detail: 'توضأ وضوءاً كاملاً: الوجه، واليدان إلى المرفقين، ومسح الرأس، والقدمان إلى الكعبين، مع طهارة البدن والثوب والمكان.',
  ),
  PrePrayerItem(
    title: 'استقبال القبلة',
    detail: 'تستقبل الكعبة بجسدك كاملاً، ونظرك إلى موضع سجودك.',
  ),
  PrePrayerItem(
    title: 'دخول الوقت',
    detail: 'تأكد من دخول وقت الصلاة: الفجر والظهر والعصر والمغرب والعشاء.',
  ),
  PrePrayerItem(
    title: 'النية',
    detail: 'انوِ الصلاة بقلبك، ولا حاجة للتلفظ بها.',
  ),
  PrePrayerItem(
    title: 'ستر العورة ومكان طاهر',
    detail: 'البس ما يستر عورتك، وصلِّ في مكان طاهر.',
  ),
  PrePrayerItem(
    title: 'الطمأنينة من أولها',
    detail: 'خذ نفساً هادئاً، وضع هاتفك وهمومك جانباً قبل أن تكبّر.',
  ),
];

/// الأخطاء الشائعة في الصلاة مع تصحيح كل خطأ.
const List<PrayerMistake> prayerMistakes = <PrayerMistake>[
  PrayerMistake(
    mistake: 'العجلة وعدم الطمأنينة',
    correction: 'اثبت في كل ركن حتى تطمئن؛ فالنقر كالديك يبطل الصلاة.',
  ),
  PrayerMistake(
    mistake: 'بسط الذراعين في السجود',
    correction: 'ارفع مرفقيك عن الأرض وباعدهما عن جنبيك.',
  ),
  PrayerMistake(
    mistake: 'تدلي اليدين في الركوع',
    correction: 'ضع كفيك على ركبتيك وفرّج بين أصابعك واقبض بهما، وباعد مرفقيك.',
  ),
  PrayerMistake(
    mistake: 'رفع الرأس أو خفضه في الركوع',
    correction: 'اجعل ظهرك شبه أفقي ورأسك بمستواه.',
  ),
  PrayerMistake(
    mistake: 'النزول باليدين قبل الركبتين',
    correction: 'انزل بالركبتين أولاً، ثم اليدين، ثم الجبهة والأنف.',
  ),
  PrayerMistake(
    mistake: 'رفع البصر إلى السماء أو الالتفات',
    correction: 'نظرك إلى موضع سجودك في القيام والركوع، وإلى سبابتك في التشهد.',
  ),
];

/// الصلاة في سطر واحد: ملخص الدرس في 9 نقاط بالترتيب.
const List<String> prayerSummaryFlow = <String>[
  'التكبير',
  'الفاتحة وسورة',
  'الركوع',
  'الاعتدال',
  'السجود',
  'الجلوس',
  'السجدة الثانية',
  'التشهد',
  'التسليم',
];
