import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/hive_boxes.dart';
import '../domain/islamic_content.dart';
import '../domain/story_models.dart';

final islamicContentServiceProvider = Provider<IslamicContentService>((ref) {
  return IslamicContentService();
});

final islamicContentListProvider =
    FutureProvider.family<List<IslamicContent>, IslamicContentCategory>(
  (ref, category) async {
    final service = ref.watch(islamicContentServiceProvider);
    return service.fetchContent(category: category);
  },
);

class IslamicContentService {
  IslamicContentService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient? get client {
    if (_client != null) return _client;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Fetches content with local offline-first fallback.
  /// 1. Try to fetch from Supabase if online.
  /// 2. If offline or error, load from local Hive cache.
  /// 3. If Hive cache empty, load bundled JSON asset (`assets/data/stories/islamic_stories.json`).
  Future<List<IslamicContent>> fetchContent({
    required IslamicContentCategory category,
  }) async {
    final cacheKey = 'category_${category.code}';

    // 1. Try to fetch from Supabase if online
    final supa = client;
    if (supa != null) {
      try {
        final response = await supa
            .from('islamic_content')
            .select()
            .eq('category', category.code)
            .order('id', ascending: true);

        final list = (response as List<dynamic>)
            .map((item) => IslamicContent.fromMap(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) {
          final cacheData = list.map((e) => e.toMap()).toList();
          await HiveBoxes.contentBox.put(cacheKey, cacheData);
          return list;
        }
      } catch (e) {
        debugPrint('Supabase fetch error for $category: $e. Using local offline cache.');
      }
    }

    // 2. Read from Hive local cache
    try {
      final cached = HiveBoxes.contentBox.get(cacheKey);
      if (cached is List && cached.isNotEmpty) {
        return cached
            .map((item) => IslamicContent.fromMap(Map<String, dynamic>.from(item as Map)))
            .toList();
      }
    } catch (e) {
      debugPrint('Hive cache read error: $e');
    }

    // 3. Fallback to bundled offline assets
    if (category == IslamicContentCategory.islamicStory) {
      try {
        final jsonStr = await rootBundle.loadString('assets/data/stories/islamic_stories.json');
        final List<dynamic> raw = jsonDecode(jsonStr);
        final stories = raw.map((item) {
          final story = IslamicStory.fromJson(item as Map<String, dynamic>);
          return story.toIslamicContent();
        }).toList();

        // Save to cache
        await HiveBoxes.contentBox.put(cacheKey, stories.map((e) => e.toMap()).toList());
        return stories;
      } catch (e) {
        debugPrint('Failed to load islamic_stories.json asset: $e');
      }
    }

    // Curated fallback
    return _offlineContent.where((item) => item.category == category).toList();
  }

  static const List<IslamicContent> _offlineContent = [
    IslamicContent(
      id: 'p1',
      title: 'قصة نبي الله إبراهيم عليه السلام (خليل الرحمن)',
      category: IslamicContentCategory.prophetStory,
      author: 'الإمام ابن كثير - البداية والنهاية',
      duration: '10 دقائق قراءة',
      contentBody: '''ولد نبي الله إبراهيم عليه السلام في أرض بابل بالعراق في بيئة غارقة في عبادة الأوثان والأصنام والكواكب والنجوم، وكان أبوه آزر يصنع هذه التماثيل بيده ويبيعها. أتاه الله رشده منذ نعومة أظفاره، فكان قلبه ينبض بالفطرة السليمة والتوحيد الخالص.

تأمل إبراهيم في السماء حين جنّ عليه الليل، فرأى كوكباً بازغاً فقال لقومه محاوراً: "هذا ربي"، فلما أفل وغاب قال: "لا أحب الآفلين". ثم رأى القمر بازغاً فقال: "هذا ربي"، فلما أفل قال: "لئن لم يهدني ربي لأكونن من القوم الضالين". ثم رأى الشمس بازغة فكرر حجته، حتى إذا غربت أعلن براءته الصريحة: "يا قوم إني بريء مما تشركون، إني وجهت وجهي للذي فطر السماوات والأرض حنيفاً وما أنا من المشركين".

دعا أباه بألطف عبارة وأرق أسلوب: "يا أبت لم تعبد ما لا يسمع ولا يبصر ولا يغني عنك شيئاً"، ولكن أباه قابله بالتهديد والوعيد: "لئن لم تنته لأرجمنك واهجرني مليا". فما كان من إبراهيم إلا أن قابل الغلظة بالإحسان وقال: "سلام عليك سأستغفر لك ربي إنه كان بي حفيا".

ولما خرج القوم إلى عيدهم، دخل إبراهيم إلى معبدهم وحطم الأصنام كلها بفأسه، وجعل الفأس في عنق كبير الأصنام. فلما رجعوا ورأوا آلهتهم مكسرة ثارت ثائرتهم وقالوا: "من فعل هذا بآلهتنا إنه لمن الظالمين؟"، فأجابهم إبراهيم بحكمة بالغة ليفضح عجز هذه الأصنام: "بل فعله كبيرهم هذا فاسألوهم إن كانوا ينطقون". فرجعوا إلى أنفسهم وأقروا بضعف حجتهم، لكن الكبر أخذهم بالعزة بالإثم.

أجمع القوم على حرقه في نار عظيمة جمعوا لها الحطب أياماً، حتى قذفوه بالمنجنيق في قلب الجحيم. وفي تلك اللحظة الحاسمة جاء الفرج الإلهي، وتنزلت الكلمة الربانية: "قلنا يا نار كوني برداً وسلاماً على إبراهيم". فخمد لهيبها ولم تحرق منه إلا وثاقه، وخرج منها سالماً غانماً آية للمؤمنين عبر العصور.

هاجر إبراهيم إلى الأرض المباركة بالشام ومصر، ورزقه الله بإسماعيل من هاجر، ثم بإسحاق من سارة، وبنى مع ولده إسماعيل الكعبة المشرفة بمكة المكرمة ورفع قواعد البيت العتيق داعياً: "ربنا تقبل منا إنك أنت السميع العليم".''',
    ),
    IslamicContent(
      id: 'p2',
      title: 'قصة نبي الله موسى عليه السلام (كليم الله)',
      category: IslamicContentCategory.prophetStory,
      author: 'الإمام ابن كثير - قصص الأنبياء',
      duration: '12 دقيقة قراءة',
      contentBody: '''ولد موسى بن عمران عليه السلام في مصر في أشد الأوقات ظلمة وقسوة، حين كان فرعون قد رأى رؤيا أفزعته بأن هلاك ملكه سيكون على يد غلام من بني إسرائيل، فأصدر أمره الشنيع بذبح كل مولود ذكر يولد في بني إسرائيل واستحياء الإناث.

أوحى الله العلي القدير إلى أم موسى وحي إلهام وتثبيت: "أن أرضعيه فإذا خفت عليه فألقيه في اليم ولا تخافي ولا تحزني إنا رادوه إليك وجاعلوه من المرسلين". وضعت وليدها في تابوت صغير وألقته في مياه نهر النيل، فساقه تيار الماء بأمر الله حتى دخل قصر فرعون نفسه.

رأته زوجة فرعون آسية بنت مزاحم، فألقى الله في قلبها محبة عظيمة له وقالت لفرعون: "قرة عين لي ولك لا تقتلوه عسى أن ينفعنا أو نتخذه ولداً". وحرم الله عليه المراضع حتى دلتهم أخته مريم على أمها، ليعود إلى حضنها كما وعد الله: "فرددناه إلى أمه كي تقر عينها ولا تحزن ولتعلم أن وعد الله حق".

نشأ موسى في كنف القصر، فلما بلغ أشده واستوى آتاه الله حكماً وعلماً. وحدث أن استغاث به رجل من شيعته ضد رجل من آل فرعون، فوكزه موسى فقضى عليه عن غير قصد، فاستغفر ربه ثم خرج خائفاً يترقب نحو مدين. هناك سقى لابنتي العبد الصالح وتزوج إحداهما ومكث يرعى الغنم عشر سنين.

وفي طريق عودته بأهله عند جبل الطور بسيناء، آنس ناراً فذهب ليقتبس منها جذوة، فنودي من الشجرة المباركة في البقعة المباركة: "يا موسى إني أنا الله رب العالمين". اصطفاه الله كليماً له وأعطاه المعجزات الباهرة: عصاه التي تنقلب حية تسعى، ويده التي تخرج بيضاء من غير سوء.

توجه موسى إلى فرعون داعياً إياه إلى توحيد الله وتحرير بني إسرائيل، فقابله فرعون بالطغيان وجمع السحرة لإبطال معجزاته. لكن سحرة فرعون ما إن رأوا عصا موسى تلقف حبالهم وعصيهم حتى خروا سجداً وقالوا: "آمنا برب العالمين رب موسى وهارون".

خرج موسى بقومه ليلاً، فتبعهم فرعون وجنوده بغياً وعدواً حتى حوصر بنو إسرائيل أمام البحر الأحمر والعدو خلفهم، فقال أصحاب موسى: "إنا لمدركون"، فرد موسى بيقين راسخ: "كلا إن معي ربي سيهدين". أوحى الله إليه أن يضرب بعصاه البحر، فانفلق اثني عشر طريقاً يابساً وكان كل فرق كالطود العظيم. نجا موسى ومن معه، وأغرق الله فرعون وجنوده ليكون لمن خلفه آية.''',
    ),
    IslamicContent(
      id: 'p3',
      title: 'قصة نبي الله يوسف عليه السلام (الصديق)',
      category: IslamicContentCategory.prophetStory,
      author: 'الإمام ابن كثير - تفسير القرآن العظيم',
      duration: '15 دقيقة قراءة',
      contentBody: '''قصة يوسف عليه السلام هي أحسن القصص كما وصفها القرآن الكريم، مليئة بالعبر والصبر الجميل وحسن التوكل على الله. بدأت القصة برؤيا رآها يوسف وهو فتى صغير: "يا أبت إني رأيت أحد عشر كوكباً والشمس والقمر رأيتهم لي ساجدين". فنصحه أبوه يعقوب عليه السلام بكتمانها خشية حسد إخوته.

امتلأت قلوب إخوته بالغيرة وقالوا: "ليوسف وأخوه أحب إلى أبينا منا ونحن عصبة"، فاحتالوا على أبيهم وأخذوا يوسف معهم إلى الصحراء وألقوه في ظلمات الجب، ثم رجعوا عشاء يبكون بقميص عليه دم كذب قائلين: "أكله الذئب". فقال يعقوب بقلب يعتصره الألم: "فصبر جميل والله المستعان على ما تصفون".

مرت قافلة مسافرة وأدلوا دلوهم، فاستبشروا بغلام جميل وباعوه في مصر بثمن بخس دراهم معدودة. اشتراه عزيز مصر وأوصى امرأته بإكرامه. شب يوسف وآتاه الله حكماً وعلماً وحسناً باهراً، فراودته امرأة العزيز عن نفسه وأغلقت الأبواب، فاستعصم وقال معاذ الله: "إنه ربي أحسن مثواي إنه لا يفلح الظالمون"، وهرب نحو الباب فشقت قميصه من دبر، وشهد شاهد من أهلها ببراءته.

دخل يوسف السجن ظلماً لسنوات، فكان فيه نعم الداعية إلى التوحيد وحسن الخلق ومعبراً للرؤى. ولما رأى ملك مصر رؤيا البقرات السبع العجاف تأكل سبعاً سماناً وعجز الكهنة عن تأويلها، تذكر ساقي الملك يوسف في السجن. فسر يوسف الرؤيا بدقة وقدم خطة اقتصادية حكيمة لإنقاذ البلاد من سنوات الجدب القادمة.

أُعلنت براءة يوسف وخرج من السجن مكرماً، وولاه الملك خزائن الأرض قائلاً له: "إنك اليوم لدينا مكين أمين". وعندما حلت سنوات القحط جاء إخوته يطلبون الميرة فعرفهم وهم له منكرون، وتدرج معهم بحكمة حتى اعترفوا بخطئهم وقالوا: "تالله لقد آثرك الله علينا وإن كنا لخاطئين"، فقال لهم بروح العفو النبيل: "لا تثريب عليكم اليوم يغفر الله لكم وهو أرحم الراحمين". وجاء بأبويه وإخوته ورفعهم على العرش وخروا له سجداً، فقال: "يا أبت هذا تأويل رؤياي من قبل قد جعلها ربي حقا".''',
    ),
  ];
}
