# إعداد المشرف بالبريد الإلكتروني

1. في Supabase افتح **SQL Editor** ونفّذ الملفات بالترتيب: `001` ثم `002` ثم `003` ثم `004_phase4_relations_admin.sql`.
2. أضف بريدك إلى قائمة المشرفين (استبدل البريد ببريدك الحقيقي، بأحرف صغيرة):

```sql
insert into private.admin_emails(email) values ('your-email@example.com')
on conflict do nothing;
```

3. افتح التطبيق: **حسابي ثم دخول المشرف**، اكتب البريد نفسه، ثم رمز التأكيد الذي يصلك.
4. عند نجاح التحقق يظهر تبويب «الإدارة» في الشريط السفلي تلقائياً.

## إضافة أو إزالة مشرف
```sql
-- إضافة
insert into private.admin_emails(email) values ('second@example.com') on conflict do nothing;
-- إزالة (تُسحب الصلاحية عند أول تحقق للحساب)
delete from private.admin_emails where email = 'second@example.com';
```

## ملاحظات أمان
- لا تضع قائمة المشرفين داخل التطبيق؛ الجدول في مخطط `private` ولا يصل إليه التطبيق مباشرة.
- يعتمد التعرف على البريد المؤكد فقط (`email_confirmed_at`) فلا يكفي أن يكتب أحدهم بريد المشرف دون استلام الرمز.
- فعّل في Supabase (Authentication) تحديد معدل إرسال رسائل البريد، وأعدّ SMTP خاصاً بك قبل النشر لأن خدمة البريد الافتراضية محدودة جداً.
