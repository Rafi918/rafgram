# مسار Novagram التجريبي لـRafGram — نتيجة الفحص النصي والخطة

تاريخ الفحص: 2027-01-02. موافقة رافي الصريحة على معالجة سورس Novagram
مسجلة. الفحص نصي فقط (GitHub API قراءة + raw)، لم يُشغّل أي كود أو
سكربت منهم، ولم يُلمس `main` (عند `33f2cb6`) ولا بناؤه الجاري.

## الخلاصة الحاسمة أولاً

الريبو العام `Novagramorg/iOS` عند الكوميت المثبّت
`4e5205b332dbb03aa5ff19f611cbc092f16a2281` (2026-11-26) **لا يحتوي سورس
Novagram نفسه**:

- `versions.json` يقول `app: 13.2` — الأساس Telegram 13.2، أقدم من
  أساس main الحالي 13.5. Xcode 27.1، Bazel 9.2.0.
- كل وحدة تحت `submodules/Novagram/` فيها ملف `BUILD` فقط؛ لا
  `Sources/` ولا `Prebuilt/`. الـBUILD يعلن
  `srcs = glob(["Sources/**/*.swift"], allow_empty = True)`.
- آلية الإخفاء موثقة بملفهم `submodules/Novagram/novagram_module.bzl`:
  الوحدة تُبنى من السورس عندهم، أو تُستورد Prebuilt
  (`lib<Module>.a` + `.swiftmodule`) بـ`--define=novagram_sdk=binary`،
  و`novagram_prebuilt_library` لحزم Telegram المعدّلة: «Only the public
  copy uses it: novagram_hidden_packages.py puts it in place of the
  package's swift_library and leaves the sources out».
- بحث الكود وجد 63 ملف BUILD يستخدم `novagram_prebuilt_*` — أي 63 حزمة
  Telegram معدّلة مصادرها محذوفة من النسخة العامة، منها `SettingsUI`
  و`TelegramUI/Components/PeerInfo/PeerInfoScreen` و`TabBarUI`
  و`PremiumUI` و`GalleryUI` و`Display` و`RMIntro`.
- لا `LICENSE` بالجذر (مؤكد من قائمة الجذر)؛ شروطهم الرسمية GPL-2.0+
  للسورس والاسم/الشعار علامة VipAds LLC — لكن السورس الفعلي غير منشور،
  فالترخيص لا يمنحنا شيئاً قابلاً للبناء هنا.

**النتيجة العملية:** لا يمكن بناء IPA من هذا الريبو كما هو، ولا نسخ
شاشة إعداداتهم حرفياً من السورس لأنه غير موجود. الطريق الصحيح: أخذ
**شكل وتركيب** إعداداتهم (وهو ما طلبه رافي) وإعادة بنائه داخل
RafGramKit على أساسنا الأحدث 13.5، مع إبقاء هذا الفرع التجريبي موثقاً
لأي سورس يظهر لاحقاً. RafGramKit الحالي أصلاً يطبق الشكل:
`RafGramSettingsViewController` (بحث أعلى، أقسام مجمعة، أيقونات ملونة،
شرح قصير تحت كل صف، روابط `rafgram://settings/<key>` بالضغط المطول،
قسم لغة عربي/إنجليزي يقلب الشاشة RTL/LTR، وإخفاء كل مفتاح غير مربوط).

## بنية إعداداتهم كما ثبتت من النص

- وحدة `Messenger` (`NovagramMessenger`) هي مجمّع الواجهة: تعتمد على
  StoryUnlock وLocalization وFolders وAutoProxy وBrand وUnreadReminder
  وChatLock وSecretVault وPremiumUnlock وCalls وCallRecording و
  VoiceChanger وUzScript، إضافة لمكتبات Telegram (ItemListUI وغيرها).
- شاشة الإعدادات نفسها: تعليق `Tips/BUILD` يسمي
  `NovagramSettingsController` وصف «Imkoniyatlar» (الإمكانيات) الذي
  يفتح شاشة Tips؛ وتعليق `ReviewPrompt/BUILD` يذكر صف «Rate Novagram»
  داخل الإعدادات و`ReviewPromptCenter` واحد للتطبيق.
- `SettingsUI` (حزمة Telegram الأصلية المعدّلة، مصدرها مخفي) تعتمد على
  `NovagramPremiumUnlock` و`NovagramLocalization` و`NovagramAnalytics`.
- `PeerInfoScreen` (قسم الحساب/الملف، مصدره مخفي) يعتمد على
  `NovagramMessenger` و`NovagramLocalization` و`NovagramAnalytics` و
  `NovagramUpdateCheck` و`NovagramChannelStats` و`NovagramCurrencyRates`
  و`NovagramReviewPrompt`.
- `TelegramUI` يعتمد على Messenger وFolders وAnalytics وAutoProxy و
  Sponsored وForwardEdit وTips وReviewPrompt وChatLock وSecretVault
  وUnreadReminder وUpdateCheck وغيرها.
- الترجمة: `NovagramLocalization` جدول نصوص مركزي `NovagramL10n.<key>`
  بلغات en/uz/ru/zh — لا عربي عندهم؛ قسمنا العربي/الإنجليزي إضافة
  RafGram خالصة فوق نفس التركيب.
- روابط إعدادات: لا `novagram://` بالريبو العام (بحث صفر)؛ روابطهم
  الداخلية داخل السورس المخفي. بديلنا جاهز: `rafgram://settings/<key>`.

## نقاط الحذف والتعطيل (خريطة مثبتة ببحث الكود)

| الوحدة | أين ترتبط (BUILD) | القرار |
|---|---|---|
| Analytics | SettingsUI، TelegramUI، PeerInfoScreen؛ تعتمد Services SDK + ReviewPrompt | حذف كامل + أيقونة `NovagramAnalyticsDuck` من TelegramUI/Images.xcassets |
| PremiumUnlock | Messenger، SettingsUI، TelegramUI، TranslateHeaderPanelComponent | حذف كامل (لا وهميات) |
| AppStoreIAP | InAppPurchaseManager | حذف؛ هو بوابة مراجعة آبل تمنع شراء Premium بالبطاقة — لا حاجة بسايد لود |
| AppleReview | AuthorizationUI؛ تعتمد Services SDK | حذف |
| ReviewPrompt/Kit | Analytics، SpeechToText، EditedHistory، RoundVideoFromGallery، ChatListUI، TelegramUI، StoryContainerScreen، PeerInfoScreen | حذف + صف Rate |
| Tips | TelegramUI | حذف شاشة الترويج؛ بديلها قسم «حول RafGram» |
| Services | Analytics، AppleReview، CurrencyRates | حذف: SDK خاص مغلق (`Codingtech2/novagram-services-ios-sdk` v1.2.0) يحمل endpoint تسجيل المراجعة ورقم demo وStatistics API URL+key — endpoints غير قابلة للفحص، ممنوعة |
| Sponsored | TelegramUI، ChatListUI، GlobalControlPanelsContext، GalleryUI وChatMessageWebpageBubbleContentNode (Bridge)؛ ChannelStats يشارك Ads SDK | حذف: `NovagramAds` SDK 3.0 مغلق (CryptoKit/DeviceCheck/Security)، بيئة `--define=novagramAdsEnvironment` افتراضها production؛ إبقاء إخفاء الممول الأصلي عندنا فقط |
| UpdateCheck | TelegramUI، PeerInfoScreen | حذف: يستعلم iTunes Lookup عن `uz.fenixuz.app` بعد الدخول؛ تحديثنا من GitHub Releases فقط |
| AutoProxy | AuthorizationUI، Messenger، TelegramUI | حذف قوائمهم؛ بديله محرك RafGram (Pool+Watchdog) واستيراد المستخدم فقط. ملاحظة: bundle موارده `uz.fenixuz.app.FenixuzAutoProxyResources` |
| BotTokenLogin | AuthorizationUI | تعطيل/حذف حتى فحص أمني خاص؛ لا يدخل RafGram افتراضياً |
| Brand | TelegramPresentationData، AuthorizationUI، Messenger | استبدال بهوية RafGram |
| CurrencyRates / ChannelStats | PeerInfoScreen | تعطيل: الأول يعتمد Services SDK، والثاني Ads SDK — لا يبقى أيٌّ منهما بلا بديل نظيف |

تنفيذ الحذف على مستوى BUILD آلياً: `overlay-nova/tools/strip_deps.py`
يحذف سطور الاعتماد المستهدفة من أي BUILD (مختبَر محلياً على عينة)،
لأن سياق الباتش الحرفي غير قابل للتحقق من قراءة raw (أسطر فارغة
مضافة بالعرض). مواصفات الباتشات الدقيقة في `patches-nova/SPECS_AR.md`.

## هوية RafGram البديلة

- الاسم RafGram، bundle `me.devrafi.rafgram`، سكيمة `rafgram`
  (نفس هوية main — لا هوية ثانية).
- حذف كل أثر: `uz.fenixuz.app` (في Telegram/BUILD وInfo.plist و
  InfoBazel.plist وConfig-AppStoreLLC.xcconfig وPrivacyInfo.xcprivacy)،
  `vipads` (run.sh وbuild-system/verify.sh وInfoPlist.strings بلغات
  en/ru/uz)، أيقونات Novagram، و`NovagramAnalyticsDuck`.
- الإسناد: GPL-2.0+ لما نأخذه من شكل/تركيب موثق + إسناد Telegram
  الأصلي؛ لا اسم ولا شعار Novagram بأي سطح.

## دمج RafGramKit بلا ازدواج

القاعدة: ميزة واحدة = مفتاح واحد = مالك واحد. عند التعارض يفوز
الأقوى المثبت عندنا، ولا يُستورد مقابل نوفا المخفي أصلاً.

| المجال | مالك RafGram | مقابل نوفا | الحكم |
|---|---|---|---|
| الإعدادات | RafGramSettingsViewController (بحث/أقسام/روابط/عربي-إنجليزي) | NovagramSettingsController (مخفي) | شكلهم، تنفيذنا |
| الخزنة | RafGramStore مشفر (محذوف/معدل بمكانه، مرة واحدة/مقيد، سرية مستثناة) | EditedHistory/SecretVault/ChatLock (مخفية) | تنفيذنا؛ لا ازدواج مفاتيح قفل/إخفاء |
| البروكسي | RafGramProxyPool+Watchdog+تشخيص | AutoProxy (مخفي + قوائمهم) | تنفيذنا فقط |
| الخط/الخلفية | RafGramWallpaper + خط عريض/عربي | — | عندنا فقط |
| البحث/التنزيل/القوالب/التذكيرات/تأكيد المكالمة | Wave2Tools/Wave3 | Search/UnreadReminder/Calls | تنفيذنا؛ تذكير غير المقروء عندهم فكرة تُدرس لا تُنسخ |
| الصوت لنص/مغير صوت/تسجيل مكالمة/CarPlay/فيديو دائري/أرقام أجنبية | — | SpeechToText/Vosk/VoiceChanger/CallRecording/CarPlay/RoundVideo/ForeignUserBlock | أفكار مستقبلية بتنفيذ نظيف عندنا إن طلبها رافي؛ CarPlay مخفي بالتوقيع المجاني |

## ما في هذا المجلد

- `overlay-nova/` — هوية + أقسام إعدادات عربي/إنجليزي + أداة حذف
  الاعتماديات.
- `patches-nova/` — مواصفات باتش دقيقة + مسودات باتش غير مُتحقق من
  سياقها الحرفي (لا تُدّعى قابلة للتطبيق قبل `git apply --check` على
  شجرة حقيقية).
- `.github/workflows/build-nova-experiment.yml` — workflow منفصل
  يدوي فقط، يثبّت كوميت نوفا، يطبق overlay/patches، ويقف عند بوابة
  «السورس مخفي» برسالة واضحة بدل بناء وهمي. لا ينشر IPA ولا Release.
  ملاحظة: مكانه داخل experiment-nova يعني أنه لا يعمل إلا إذا نُقل
  لجذر الريبو على الفرع التجريبي — قرار رافي.
- `GATES_AR.md` — بوابات قبل أي IPA.

## الفرع على GitHub

انظر تقرير التنفيذ: إنشاء `experiment/novagram-base` حُوّل عبر أداة
GitHub الرسمية من main دون لمسه؛ النتيجة موثقة بالتقرير، ولا يُدّعى
إنشاء إن لم تؤكده الأداة.
