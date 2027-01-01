# مواصفات باتشات نوفا — دقيقة، بلا ادعاء تطبيق

سياق الباتش الحرفي غير قابل للتحقق من قراءة raw (العرض يضيف أسطراً
فارغة)، لذا لا باتش هنا يُدّعى قابلاً للتطبيق. التنفيذ المعتمد لحذف
الاعتماديات هو `overlay-nova/tools/strip_deps.py` (مختبَر محلياً).
المسودة `0001-strip-banned-deps.draft.patch` توثق الشكل المتوقع فقط،
وتُستبدل بباتش حقيقي بعد أول `git apply --check` ناجح على شجرة
مستنسخة داخل CI.

## الباتشات المطلوبة بالترتيب

1. **حذف الاعتماديات المحظورة** (آلي بالأداة): من كل BUILD سطور
   Analytics/PremiumUnlock/AppStoreIAP/AppleReview/ReviewPrompt(+Core)/
   Tips/ServicesSDK(+UI)/Sponsored(+Bridge)/AdsSDK/UpdateCheck/
   AutoProxy/BotTokenLogin/CurrencyRates/ChannelStats. الملفات
   المثبتة ببحث الكود: SettingsUI، TelegramUI، PeerInfoScreen،
   Messenger، TranslateHeaderPanelComponent، InAppPurchaseManager،
   AuthorizationUI، ChatListUI، GlobalControlPanelsContext، GalleryUI،
   ChatMessageWebpageBubbleContentNode، StoryContainerScreen،
   ContactListUI/CallListUI (ChatLock/SecretVault تبقى مؤقتاً حتى
   استبدالها بخزنة RafGram)، ووحدات نوفا الباقية.
2. **حذف الوحدات نفسها**: مجلدات Analytics وPremiumUnlock وAppStoreIAP
   وAppleReview وReviewPrompt وReviewPromptKit وTips وServices و
   Sponsored وUpdateCheck وAutoProxy وBotTokenLogin وCurrencyRates و
   ChannelStats — بعد نجاح (1) وبناء تحقق، حتى لا ينكسر تحميل Bazel.
3. **الهوية**: استبدال `uz.fenixuz.app` بـ`me.devrafi.rafgram` في
   Telegram/BUILD وTelegram/Telegram-iOS/Info.plist وInfoBazel.plist و
   Config-AppStoreLLC.xcconfig وPrivacyInfo.xcprivacy؛ حذف `vipads`
   من run.sh وbuild-system/verify.sh وInfoPlist.strings (en/ru/uz)؛
   حذف `NovagramAnalyticsDuck.imageset` وأيقونات/اسم Novagram؛ سكيمة
   `rafgram` وروابط `rafgram://settings/<key>`.
4. **الإعدادات**: لا سورس لشاشتهم؛ التركيب يُنفذ في RafGramKit
   (بحث/أقسام/أيقونات/روابط/عربي-إنجليزي) وصف واحد في قسم الحسابات
   يفتحها، بلا صف Rate وبلا Tips وبلا Premium وهمي.
5. **الترجمة**: جدولنا العربي/الإنجليزي بدل `NovagramL10n`
   (en/uz/ru/zh)؛ لا نص ظاهر بلا مفتاح، ولا مفتاح بلا ربط فعلي.
6. **بوابة السورس المخفي**: قبل أي بناء، فحص وجود `Sources/` أو
   `Prebuilt/` للوحدات والحزم الـ63؛ غيابها = توقف برسالة واضحة
   (الحالة اليوم)، لا بناء وهمي ولا IPA.
