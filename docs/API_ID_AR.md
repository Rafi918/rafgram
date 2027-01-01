# تسجيل api_id و api_hash — خطوات رافي

هاي القيم سرّية. لا ترسلها بالمحادثة أبداً، ولا تكتبها بأي ملف بالمستودع.
مكانها الوحيد: أسرار GitHub.

## 1) سجّل التطبيق عند تيليغرام

1. افتح من متصفحك: `my.telegram.org` وسجّل دخول برقمك (يوصلك كود بتيليغرام).
2. اضغط **API development tools**.
3. املأ النموذج:
   - **App title:** `RafGram`
   - **Short name:** `rafgram`
   - **Platform:** `iOS`
   - **Description:** `Unofficial Telegram client for iOS with extra privacy, connection and customization features. Personal open-source project.`
4. اضغط **Create application**. راح تظهر قيمتا **api_id** و **api_hash**.

## 2) دخّلهما أسراراً في GitHub

1. افتح مستودع `Rafi918/rafgram` ثم **Settings**.
2. من القائمة: **Secrets and variables** ثم **Actions**.
3. اضغط **New repository secret** وأنشئ سرّين بالضبط بهالأسماء:
   - `TG_API_ID` وقيمته api_id
   - `TG_API_HASH` وقيمته api_hash
4. لا تشارك القيم ويا أي أحد. إذا انكشفت، أعد توليدها من نفس صفحة تيليغرام.

## 3) بعدها

گول «دخلتهن» فقط، بدون القيم. البناء يقرأهما من الأسرار ويفشل برسالة
واضحة إذا غاب أي واحد منهما.
