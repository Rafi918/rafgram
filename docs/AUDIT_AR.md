# تقرير فحص وإصلاح RafGram — دفعة واحدة بلا بناء

التاريخ: 2027-01-01. الأساس: أحدث `main` في `Rafi918/rafgram` عند بدء العمل:
`d36a17c27ae91c0685dcc3497be640c495ae1fc6`
(«Fix PeerInfoScreen compile: capture context in RafGram closures»).
الـ upstream المثبّت: Telegram-iOS 13.5 (`release-13.5`،
`4334a025cfdfcbf10ed5d98d5f07914797e7c19f` حسب `UPSTREAM.md`).

**لم يُبنَ المشروع ولم يُشغَّل أي كود منه**، تنفيذاً لأمر رافي بمنع إعادة
البناء قبل تقرير الفحص. كل ما يلي فحص نصي: سياقات الباتشات مقابل upstream
13.5، والـ imports/deps/visibility/allowlists، ومحاكاة نصية لتطبيق الباتشات
0001–0013 بالتتابع على نسخ upstream في الذاكرة. لذلك لا يوجد أي ادعاء بأن
التجميع نجح؛ ذلك يحتاج بناءً واختبار جهاز لاحقين.

## تقييم commit ‏d36a17c

التقاط `rafGramContext` في إغلاقات 0012 كان صحيح الاتجاه لكنه غير كافٍ:
لم يعالج أنواع Postbox بلا import/dep في موديول خارج `package_group`
‏clients، ولا `push(rafGramSettings)` بنوع خاطئ، ولا غياب
`rafGramStartWatchdog` الحقيقي، ولا بقاء `accountKey` على `default` حتى فتح
الإعدادات. هذه الدفعة تستبدل ذلك المسار كله بمساعد داخل TelegramCore.

## ما فُحص

- سياقات كل hunk معدَّل مقابل upstream 13.5 بمحاكاة تطبيق متتابعة
  (0001→0013): كل السياقات وُجدت وطُبّقت؛ بقيت فروق إزاحة أرقام أسطر فقط
  في بعض الـ hunks (يتحمّلها `git apply` بالبحث عن السياق)، ولا سياق مفقوداً.
- أعداد أسطر كل hunk (old/new) أُعيد حسابها وتصحيحها آلياً.
- كل `import RafGramKit` في الشجرة النهائية مقابل dep ‏`//RafGramKit:RafGramKit`
  في BUILD الخاص بموديوله: Display، TelegramCore، ProfileScreen (0002)،
  TelegramUI (0004)، ChatListUI/TranslateUI/ChatMessageTextBubbleContentNode/
  ChatListV2Screen (0010)، WallpaperBackgroundNode (0011)، PeerInfoScreen
  (0012). لا dep مكرراً (حُذف تكرار TelegramUI من 0010).
- Postbox visibility: `PeerInfoScreen` و`ProfileScreen` خارج
  `package_group(name = "clients")` في `submodules/Postbox/BUILD`، و
  `TelegramCore` داخله ومستثنى من فحصي `AllowedImporters.txt` و
  `AllowedPostboxAccess.txt`.
- ملفات الشجرة النهائية التي تستخدم `.postbox` خارج TelegramCore كلها
  مدرجة أصلاً في `AllowedPostboxAccess.txt` (AccountUtils، ChatListNode،
  PeerInfoScreen.swift، AppDelegate، SharedAccountContext،
  WallpaperBackgroundNode)؛ لا إضافة جديدة لازمة، ولا ملف مدرج فقد استخدامه
  بسبب هذه الدفعة. ترتيب القائمة الأبجدي لم يُمس.
- بقايا ممنوعة بُحث عنها نصياً: `push(rafGramSettings)`،
  `FetchVideoMediaResource` في 0012، `RafGramProxyWatchdog.shared.start()`
  في مسار الإعدادات، تعيين `accountKey =` مباشرة في الإعدادات،
  `Dictionary(uniqueKeysWithValues:)` في ProxyPool، بحث بلا limit.

## ما أُصلح

### عوائق تجميع مؤكدة

1. **0010**: `params.chatLocation.peerId` اختياري. أصبح
   `params.chatLocation.asChatLocation.peerId?.toInt64()` مع `if let`، فلا
   `toInt64()` على Optional، وcustom contents (nil) تتجاوز قفل المحادثة.
2. **0012**: حذف `push(rafGramSettings)` (يريد Display `ViewController`).
   الشاشة `UITableViewController` وتُدفع بـ
   `self.controller?.navigationController?.pushViewController(_:animated:)`
   كما في مسار البروفايل 0003.
3. **0012/0011/0006**: نُقل ربط البحث/التنزيل كله إلى مساعد جديد داخل
   TelegramCore: `submodules/TelegramCore/Sources/Utils/RafGramToolsWiring.swift`
   ‏(`rafGramWireTools(account:)`). هو وحده يلمس Postbox
   (Message/MessageId/PeerId/MediaResource/MediaBox). حُذف dep/import
   ‏`FetchVideoMediaResource` غير اللازم. **0013** لم يعد يضيف
   `PeerInfoScreenSettingsActions.swift` إلى allowlist؛ بقي ملف الباتش باسمه
   القديم لأن دفع الـ snapshot لا يحذف ملفات ضمن الـ commit نفسه، ومحتواه
   الآن تعليق توثيقي في `AllowedPostboxAccess.txt` يشرح لماذا لا إدخال.

### وظيفي حرج

- **حساب خاطئ**: `RafGramStore.syncAccount(peerId:)` عند تفعيل/تبديل الحساب
  الأساسي في `SharedAccountContext` (0004)، وكل hooks الشبح/الأرشيف/
  view-once تمرّر حسابها صراحة (`isOn(_:accountPeerId:)`، vault وregistry
  مقسّمة بالحساب). لم يعد شيء ينتظر فتح الإعدادات، ولا replay لحساب خلفي
  يقلب المتجر المشترك. Ghost شمل: read legacy، SyncCore peer/thread reads،
  typing، online (يُمرَّر accountPeerId عبر `AccountPresenceManager`)، stories.
- **0008**: الحد الفعلي `settingsAddAccountLimit` (3/4) صار يقبل
  `unlimitedAccounts: Bool` ويرفع إلى 100 عند تفعيل المفتاح لحساب السياق؛
  SettingsModel بقي Foundation-only. مسار legacy في 0012 يربط حده inline
  بالمفتاح نفسه. ثوابت `AccountUtils` صارت computed تقرأ مفاتيح RafGram من
  suite المجموعة وترجع 100 فقط عند تفعيل أي حساب، وإلا 3/4 كما كانت.
  اختبار SettingsModel صار يتوقع `.rafgram` أولاً في advanced ويختبر الحد.
- **Watchdog**: مسارا الإعدادات (بروفايل وlegacy) وتفعيل الحساب الأساسي
  يستدعون `account.network.rafGramStartWatchdog(accountManager:)` الحقيقي.
- **ChatListV2** (0010): مزامنة accountKey، مراقب `.rafGramFlagsChanged`
  يرفع `rafGramRefreshToken` في كل الصفحات (root + folders عبر
  `allPageData`) ويعيد تطبيق اشتراكات الستوريز، ويُزال في `deinit`.
  الفلترة نفسها كانت تصل V2 أصلاً عبر `chatListNodeEntriesForView`.
- **المحذوف**: `decision(..., atDeletion:)`؛ إنقاذ عند الحذف لا يقتله شرط
  proactive، وhook الحذف يمرّر `atDeletion: true`.
- **مؤقّت فيديو >60**: نزع المؤقّت يستخدم `isMediaViewTimer` upstream نفسه
  مع media، فيشمل مؤقّت فيديو مبدوءاً يساوي مدة أطول من 60 ثانية؛ Autoclear
  يبقى view timer دائماً. mark-consumed وautoremove يمرّران accountPeerId.
- **بحث**: المساعد يستبعد `Namespaces.Peer.SecretChat`، ويقصّ 250 لكل
  variant و1000 إجمالاً مع dedupe؛ و`RafGramSuperSearch` يقصّ المعالجة إلى
  1000 والنتيجة إلى `maxHits = 300`.
- **مسح الخزنة**: `wipeArchive()` يمسح ملفات حسابه و`clearRegistry` لسجل
  الوسائط وin-flight الخاصة بالحساب، وينشر flags-changed.
- **تنزيل**: تعيين `telegramExecutor` يطلق `pump()` (didSet)، و
  `activate()` تُستدعى عند الربط/تفعيل الحساب.
- **تذكير**: لا يُحفظ إلا بعد نجاح الجدولة؛ الفشل لا يترك entry ميتاً.
- **خط 0007**: لا قصّ عند `sizeDelta = 0` (الحجم الأصلي يبقى كما هو)،
  و`medium/semibold/bold/light` تمر عبر `with()` فتشملها إعدادات الخط،
  و`fontPrefs` صار cached في RafGramStore (مسار ساخن).
- **Kit**: `import CoreImage` في RafGramWallpaper؛ ProxyPool بلا
  `Dictionary(uniqueKeysWithValues:)` (مفتاح query مكرر لا ينهار، أول قيمة
  تفوز)؛ `accountKey.didSet` لا ينشر إلا عند تغيّر فعلي.
- **هوية/روابط 0001**: `AppNameInfoPlist` وCFBundleDisplayName/Name صارت
  RafGram؛ `rafgram://` تُطبَّع إلى `tg://` في `handleOpenURL` و
  `openUrlWhenReady`، فتعمل `rafgram://proxy?...` و`rafgram://resolve?...`
  كروابط tg.

## ما بقي مشكوكاً — يحتاج بناءً/جهازاً

- لا تجميع ولا اختبار جهاز حدثا؛ صحة أنواع Swift في الـ hunks الجديدة
  (جواب SyncCore thread، تمرير presence، مراقب ChatListV2، مساعد
  TelegramCore، دفع legacy) فحصها نصي فقط.
- `rafgram://settings` تتحول إلى `tg://settings` غير المعروف downstream؛
  غير مدعومة حتى يثبت معالج.
- المتجر/watchdog/الأدوات singleton تتبع الحساب الأساسي غالباً؛ الـ APIs
  المقسّمة بالحساب تصلح hooks الخلفية، لكن واجهة الإعدادات والبحث والتنزيل
  لحساب غير أساسي لم تُختبر.
- `AccountUtils` computed constants تقرأ suite مباشرة بلا RafGramKit؛
  سلوكها عند غياب suite أو مفاتيح قديمة يحتاج تأكيد جهاز.
- إزاحات أرقام أسطر بعض الـ hunks عن مواضعها الفعلية بعد الباتشات السابقة؛
  السياقات نفسها مطابقة، لكن `git apply --check` في workflow البناء هو الحكم.
- اسم ملف 0013 القديم باقٍ (انظر أعلاه)؛ حذفه فعلياً يحتاج commit حذف منفصل
  أو دفعاً يدعم الحذف، وكلاهما خارج شرط الـ commit الواحد هنا.
