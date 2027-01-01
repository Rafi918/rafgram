# overlay-nova

طبقة RafGram فوق شجرة Novagram المثبّتة، منفصلة عن overlay الأساس
الرسمي وباتشات 0001–0014:

- `identity.json` — هوية RafGram البديلة (نفس هوية main).
- `settings-sections.json` — تركيب أقسام الإعدادات بشكل Novagram
  (بحث، تجميع، أيقونة ملونة، شرح قصير، رابط إعدادات) بعناوين
  عربي/إنجليزي؛ التنفيذ الفعلي في RafGramKit
  (`RafGramSettingsViewController`)، وهذا الملف مرجع التركيب للفرع.
- `tools/strip_deps.py` — حذف آلي لسطور اعتماد الوحدات المحظورة من
  ملفات BUILD (Analytics/PremiumUnlock/AppStoreIAP/AppleReview/
  ReviewPrompt/Tips/Services/Sponsored/UpdateCheck/AutoProxy/
  BotTokenLogin/CurrencyRates/ChannelStats). يُشغّل على شجرة
  مستنسخة داخل CI فقط، ويطبع كل سطر حذفه؛ لا يشغّل أي كود من نوفا.
