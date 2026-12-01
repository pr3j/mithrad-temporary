// Persian strings for one group of panels. English key, Persian value.

export const faPanelsA: Record<string, string> = {
  // Password generator
  "Password Generator": "تولیدکننده رمز عبور",
  Random: "تصادفی",
  Diceware: "دایس‌ور",
  PIN: "پین",
  Pronounceable: "قابل تلفظ",
  "Apple Style": "سبک اپل",
  "History ({count})": "تاریخچه ({count})",
  "{bits} bits": "{bits} بیت",
  "Apple-style passwords follow this format:": "رمزهای سبک اپل این قالب را دارند:",
  "Mixed case letters and digits, 3 groups of 6. No options to configure.":
    "حروف بزرگ و کوچک به‌همراه رقم، سه گروه شش‌تایی. تنظیمی ندارد.",
  "Session history": "تاریخچه این نشست",
  "Cleared when you close the app.": "با بستن برنامه پاک می‌شود.",
  "Clear history": "پاک کردن تاریخچه",
  Length: "طول",
  Words: "واژه‌ها",
  Separator: "جداکننده",
  none: "بدون",
  space: "فاصله",
  "Capitalize words": "بزرگ کردن حرف اول واژه‌ها",
  "Append digit": "افزودن رقم به آخر",
  "7,774-word EFF large wordlist, about 12.9 bits per word":
    "فهرست ۷۷۷۴ واژه‌ای EFF، حدود ۱۲٫۹ بیت برای هر واژه",
  Digits: "رقم‌ها",
  "A-Z Uppercase": "A-Z حروف بزرگ",
  "a-z Lowercase": "a-z حروف کوچک",
  "0-9 Numbers": "0-9 رقم",
  "!@# Symbols": "!@# نمادها",
  "Exclude ambiguous (0, O, 1, l, I)": "بدون نویسه‌های گیج‌کننده (0, O, 1, l, I)",
  "Alternating consonant-vowel syllables, easy to say and remember.":
    "هجاهای صامت و مصوت یکی در میان، راحت برای گفتن و به‌خاطر سپردن.",
  "Regenerate password": "تولید دوباره رمز عبور",
  "Copy password": "کپی رمز عبور",

  // Security report
  Low: "پایین",
  Mid: "میانی",
  High: "بالا",
  Good: "خوب",
  "Needs Work": "نیاز به بهبود",
  Refresh: "به‌روزرسانی",
  Recommendations: "پیشنهادها",
  "Password Strength": "قدرت رمز عبور",
  "Only login passwords and SSH-key passphrases are scored ({total} of {entries} entries). Notes, folders, identities, and card CVVs are skipped.":
    "فقط رمز عبور ورودی‌ها و عبارت عبور کلیدهای SSH سنجیده می‌شود ({total} از {entries} ورودی). یادداشت‌ها، پوشه‌ها، هویت‌ها و CVV کارت‌ها در این سنجش نیستند.",
  "Password Reuse": "استفاده دوباره از رمز",
  "No reused passwords detected.": "رمز تکراری پیدا نشد.",
  "Shared by {count} entries": "بین {count} ورودی مشترک است",
  "{count} entries in {tier} tier": "{count} ورودی در سطح {tier}",
  Soon: "به‌زودی",
  Healthy: "سالم",
  "No Expiry": "بدون انقضا",

  // Import and export
  "Bitwarden JSON, LastPass CSV, Mithrad JSON":
    "Bitwarden JSON, LastPass CSV, Mithrad JSON",
  "Mithrad JSON": "Mithrad JSON",
  "Mithrad JSON, CSV (plaintext, handle with care)":
    "Mithrad JSON, CSV (متن ساده، با احتیاط)",
  "Imports are encrypted with the target tier key right away, passwords are never stored in plaintext. TOTP secrets are included where the export provides them.":
    "ورودی‌ها همان لحظه با کلید سطح مقصد رمزنگاری می‌شوند و رمزها هرگز به‌صورت متن ساده ذخیره نمی‌شوند. اگر خروجی کد TOTP داشته باشد، آن هم منتقل می‌شود.",
  "Unencrypted JSON export from Bitwarden":
    "خروجی JSON رمزنگاری‌نشده از Bitwarden",
  "In Bitwarden: Tools -> Export Vault -> Format: JSON (unencrypted)":
    "در Bitwarden: Tools -> Export Vault -> Format: JSON (unencrypted)",
  "CSV export from the LastPass vault": "خروجی CSV از گاوصندوق LastPass",
  "In LastPass: Account Options -> Advanced -> Export":
    "در LastPass: Account Options -> Advanced -> Export",
  "CSV export from 1Password 7/8 desktop app":
    "خروجی CSV از برنامه دسکتاپ 1Password 7/8",
  "In 1Password: select items -> right-click -> Export -> CSV":
    "در 1Password: موارد را انتخاب کنید -> راست‌کلیک -> Export -> CSV",
  "Paste the export.data JSON found inside the .1pux file":
    "محتوای JSON فایل export.data داخل فایل .1pux را اینجا بچسبانید",
  "1PUX is a ZIP, rename it to .zip, extract it, and open export.data in a text editor. Paste its full contents here.":
    "فایل 1PUX یک ZIP است. نامش را به .zip تغییر دهید، استخراج کنید و export.data را در یک ویرایشگر متن باز کنید. کل محتوایش را اینجا بچسبانید.",
  "A plain JSON export from another Mithrad vault":
    "یک خروجی JSON ساده از گاوصندوق دیگری در میتراد",
  "Use File -> Export -> JSON from within Mithrad":
    "در میتراد از File -> Export -> JSON استفاده کنید",
  "Import into tier": "ورود به سطح",
  "Low (Decoy)": "پایین (فریب)",
  "Mid (Daily)": "میانی (روزمره)",
  "High (Sensitive)": "بالا (حساس)",
  "Choose file...": "انتخاب فایل...",
  "Choose import file": "انتخاب فایل ورودی",
  Data: "داده",
  "Importing...": "در حال ورود...",
  "Import into {tier} tier": "ورود به سطح {tier}",
  "Import complete": "ورود کامل شد",
  "{count} entries imported": "{count} ورودی وارد شد",
  "{count} skipped (empty or invalid)": "{count} مورد رد شد (خالی یا نامعتبر)",
  "Tier to export": "سطح برای خروجی",
  Format: "قالب",
  "CSV (universal)": "CSV (همه‌جا)",
  "Exported files contain plaintext passwords.":
    "فایل‌های خروجی رمز عبور را به‌صورت متن ساده دارند.",
  "Store or transfer them with extreme care. TOTP secrets are not included in exports.":
    "آن‌ها را با احتیاط زیاد نگه دارید یا جابه‌جا کنید. کدهای TOTP در خروجی نیستند.",
  "I understand this file will contain": "می‌دانم این فایل شامل",
  "plaintext passwords": "رمز عبور به‌صورت متن ساده",
  "and I will keep it secure.": "است و آن را در جای امن نگه می‌دارم.",
  "Export {tier} as {format}": "خروجی {tier} به صورت {format}",
  "Exporting...": "در حال خروجی گرفتن...",
  "File saved successfully.": "فایل با موفقیت ذخیره شد.",
  "Save Mithrad export": "ذخیره خروجی میتراد",

  // Recovery
  "Back to unlock": "بازگشت به صفحه باز کردن",
  "Emergency Recovery": "بازیابی اضطراری",
  "Restore access using your emergency shares":
    "با سهم‌های اضطراری دسترسی را برگردانید",
  "No emergency access configured": "دسترسی اضطراری تنظیم نشده",
  "This vault has no emergency recovery set up. Without the master password there is no way to recover it.":
    "برای این گاوصندوق بازیابی اضطراری تنظیم نشده است. بدون رمز اصلی راهی برای بازیابی نیست.",
  "This vault requires": "این گاوصندوق به",
  "{threshold} of {total}": "{threshold} از {total}",
  "shares to recover.": "سهم برای بازیابی نیاز دارد.",
  "Emergency shares": "سهم‌های اضطراری",
  "Share {number}": "سهم {number}",
  "Remove share": "حذف سهم",
  "Add another share": "افزودن سهم دیگر",
  "Set a new master password": "تعیین رمز اصلی جدید",
  "New master password": "رمز اصلی جدید",
  "Confirm new password": "تکرار رمز جدید",
  "Recovering resets your auth chain to this new password only. Any pattern, extra password, or security question step is removed. You will need to set up emergency access again afterward.":
    "بازیابی، زنجیره امنیتی را فقط به همین رمز جدید محدود می‌کند. هر الگو، رمز اضافی یا پرسش امنیتی حذف می‌شود. بعد از آن باید دسترسی اضطراری را دوباره تنظیم کنید.",
  "You need at least {count} shares.": "حداقل به {count} سهم نیاز دارید.",
  "Passwords don't match.": "رمزها یکی نیستند.",
  "Recovering...": "در حال بازیابی...",
  "Recover Vault": "بازیابی گاوصندوق",

  // Panic wipe and factory reset
  "Global Panic Wipe": "پاک‌سازی اضطراری کل",
  "All tiers will be destroyed": "همه سطح‌ها نابود می‌شوند",
  "This overwrites every entry in every tier three times, then deletes the vault file.":
    "هر ورودی در همه سطح‌ها سه بار بازنویسی می‌شود و بعد فایل گاوصندوق حذف می‌شود.",
  "Type this to confirm:": "برای تایید این را بنویسید:",
  "Wipe Everything": "پاک کردن همه چیز",
  "Wiping...": "در حال پاک‌سازی...",
  "Factory Reset": "بازنشانی کارخانه",
  "Deletes the vault and all its traces": "گاوصندوق و همه ردپاهایش را حذف می‌کند",
  "This permanently deletes the current vault file, its duress shadow, and every sync mirror, then takes Mithrad back to the first-launch create-vault screen. Your window and theme preferences are kept.":
    "فایل فعلی گاوصندوق، نسخه سایه اجبار و همه نسخه‌های هم‌گام‌سازی برای همیشه حذف می‌شوند و میتراد به صفحه ساخت گاوصندوق در اولین اجرا برمی‌گردد. تنظیمات پنجره و پوسته شما می‌ماند.",
  "Resetting...": "در حال بازنشانی...",
  "Delete Everything": "حذف همه چیز",

  // Tier access block
  "Hidden while traveling": "در حالت سفر پنهان است",
  "This tier is hidden because travel mode is active. Turn off travel mode in Settings to see it again.":
    "این سطح چون حالت سفر فعال است پنهان شده. برای دیدن دوباره آن، حالت سفر را در تنظیمات خاموش کنید.",
  "Outside allowed hours": "خارج از ساعت‌های مجاز",
  "This tier is only accessible between {start} and {end}.":
    "این سطح فقط بین {start} و {end} در دسترس است.",
  "Enter PIN to view this tier": "برای دیدن این سطح پین را وارد کنید",
  "Incorrect PIN": "پین نادرست",
  Clear: "پاک کردن",
  "Delete last digit": "حذف آخرین رقم",
  "Checking...": "در حال بررسی...",
  "Unlock Tier": "باز کردن سطح",
};
