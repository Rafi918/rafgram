# بناء RafGram على Bitrise — خطوات رافي

تجربة Bitrise Pro المجانية بدت وتنتهي **31 يناير 2027**. لا دفع ولا بطاقة إضافية.

## الطريق المفضل: Build Hub (الأسرار تبقى بGitHub)

Build Hub يشغّل نفس GitHub Actions workflow مالنا على أجهزة Bitrise، فتبقى
`TG_API_ID` و`TG_API_HASH` بأسرار GitHub ولا تعيد إدخالها.

ملاحظة مهمة: Build Hub منتج منفصل عن Bitrise CI، وتجربته المجانية 14 يوم
منفصلة عن تجربة Pro CI. بصور حسابك كان زر **Start 14-day free trial**
تحت **Build Hub**، يعني التجربة بعدها ما بدت.

1. افتح [فوترة مساحة Bitrise](https://app.bitrise.io/workspaces/24a2ae3cc2fd2c6a/settings/billing)
   وانزل لبطاقة **Build Hub** واضغط **Start 14-day free trial**.
   إذا طلب بطاقة أو ظهر مبلغ، وقّف ودز صورة الشاشة.
2. من القائمة اليسرى افتح **Build Hub** ثم أنشئ **Machine Pool** جديد:
   - الاسم: `rafgram`
   - النظام: macOS بأحدث Xcode متاح
   - الجهاز: أقوى Mac متاح بالتجربة
   - العدد: جهاز واحد
3. عند طلب الربط، ثبّت تطبيق **Bitrise - Build Hub** على حساب GitHub
   مالك واختر مستودع `rafgram` فقط إن أمكن، مو كل المستودعات.
4. بعد إنشاء التجمع، الليبل يصير `bitrise-runner-rafgram`.
5. گول «ربطت Build Hub» فقط. بعدها نشغّل
   **Build RafGram IPA (Bitrise Build Hub)** من تبويب Actions بالمستودع،
   وهو يقرأ الأسرار من GitHub مباشرة.

## الطريق البديل: Bitrise CI الأصلي

إذا تعذّر Build Hub، ملف `bitrise.yml` بالمستودع جاهز بنفس تصميم overlay.
بهالحالة فقط لازم تدخّل الأسرار مرة ثانية داخل Bitrise:

1. بمساحة Bitrise اضغط **Add new app** واربط GitHub واختر `Rafi918/rafgram`.
2. اختر فرع `main` وملف الإعداد `bitrise.yml` من المستودع.
3. افتح التطبيق ثم **Workflows** ثم تبويب **Secrets**.
4. أنشئ سرّين بنفس الأسماء بالضبط: `TG_API_ID` و`TG_API_HASH`،
   والقيم من تسجيلك القديم ب`my.telegram.org`. لا تدز القيم بالمحادثة.
5. شغّل workflow اسمه `rafgram` على فرع `main`.

الناتج بكلتا الطريقتين: `RafGram.ipa` غير موقّع ويا `RafGram.ipa.sha256`.
