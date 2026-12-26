# Rahyar Server-Side Entry Validation Function

این تابع سمت سرور (Appwrite Function) از جعل هویت، دست‌کاری `ownerId`، جعل نام نمایشی، ثبت امتیاز غیرواقعی در `scores` (بیش از ۱۰٬۰۸۰ دقیقه در ۷ روز) و حملهٔ DoS با شناسهٔ تکراری جلوگیری می‌کند.

## متغیرهای محیطی (Environment Variables) در Appwrite Console

- `APPWRITE_DATABASE_ID`: `rahyar`
- `APPWRITE_API_KEY`: کلید API سرور با دسترسی `users.read` و `databases.read` / `databases.write` (فقط در تنظیمات مخفی Function در Console ذخیره شود، نه در کد کلاینت)
- `APPWRITE_FUNCTION_API_ENDPOINT` و `APPWRITE_FUNCTION_PROJECT_ID`: به‌صورت خودکار توسط Appwrite تزریق می‌شوند.

## رویدادها (Events)

برای حالت ممیزی خودکار روی جدول‌ها، رویدادهای زیر را در تنظیمات Function فعال کنید:

- `databases.rahyar.tables.*.rows.*.create`
- `databases.rahyar.tables.*.rows.*.update`

## زمان اجرا

- Runtime: `python-3.12`
- Entrypoint: `src/main.py`
