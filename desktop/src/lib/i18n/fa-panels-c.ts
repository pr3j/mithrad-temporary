// Persian strings for one group of panels. English key, Persian value.

export const faPanelsC: Record<string, string> = {
  // Backups panel
  "Backups wrap your entire vault file in an extra encryption layer keyed by Seed B (shown once when you created this vault), completely independent of your master password. Restoring requires Seed B, plus whatever password/auth-chain was active when the backup was taken.":
    "پشتیبان‌گیری کل فایل گاوصندوق شما را در یک لایه رمزنگاری اضافی می‌پیچد. کلید این لایه از Seed B می‌آید که یک بار هنگام ساخت گاوصندوق نشان داده شد و کاملاً از رمز اصلی شما جدا است. برای بازیابی به Seed B نیاز دارید، به‌همراه رمز عبور یا زنجیره امنیتی که هنگام گرفتن آن پشتیبان فعال بود.",
  "Choose backup folder": "انتخاب پوشه پشتیبان",
  "Backup saved: {file}": "پشتیبان ذخیره شد: {file}",
  "Scheduled backups": "پشتیبان‌گیری زمان‌بندی‌شده",
  "Automatically run when the vault is unlocked and due":
    "وقتی گاوصندوق باز است و زمانش رسیده باشد، خودکار اجرا می‌شود",
  Frequency: "بسامد",
  Daily: "روزانه",
  Weekly: "هفتگی",
  Monthly: "ماهانه",
  "Backup folder": "پوشه پشتیبان",
  "Choose a folder...": "یک پوشه انتخاب کنید...",
  "Keep at most": "حداکثر نگه‌داری",
  "backups (oldest pruned first)":
    "پشتیبان (قدیمی‌ترین‌ها اول حذف می‌شوند)",
  "Last backup: {date}": "آخرین پشتیبان‌گیری: {date}",
  "Backing up...": "در حال پشتیبان‌گیری...",
  "Run Backup Now": "همین حالا پشتیبان بگیر",
  "Choose a backup folder first": "اول یک پوشه پشتیبان انتخاب کنید",
  "Backups ({count})": "پشتیبان‌ها ({count})",
  "Restore from a backup file": "بازیابی از فایل پشتیبان",
  "Choose backup file": "انتخاب فایل پشتیبان",
  "Vault restored": "گاوصندوق بازیابی شد",
  "Lock and unlock the app to use the restored vault, it now requires the password/auth-chain from when this backup was taken.":
    "برنامه را قفل و دوباره باز کنید تا گاوصندوق بازیابی‌شده بالا بیاید. از این پس رمز عبور یا زنجیره امنیتی زمان گرفتن این پشتیبان لازم است.",
  "This overwrites your live vault file with the chosen backup":
    "این کار فایل گاوصندوق فعال شما را با پشتیبان انتخابی جایگزین می‌کند",
  "Choose backup file...": "فایل پشتیبان را انتخاب کنید...",
  "Seed B (shown once at vault creation)":
    "Seed B (یک بار هنگام ساخت گاوصندوق نشان داده شد)",
  "Restoring...": "در حال بازیابی...",

  // Sync panel
  "No pending changes.": "تغییری در انتظار نیست.",
  "1 pending change": "۱ تغییر در انتظار",
  "{count} pending changes": "{count} تغییر در انتظار",
  "Choose an admin passphrase of at least 8 characters.":
    "یک عبارت عبور مدیر با حداقل ۸ نویسه انتخاب کنید.",
  "Passphrases don't match.": "عبارت‌های عبور یکسان نیستند.",
  "This device isn't set up for sync yet.":
    "این دستگاه هنوز برای هم‌گام‌سازی تنظیم نشده است.",
  "Only one device in a family should be the sync admin: the one that reviews and approves changes other paired devices propose. Set this device up as the admin only if that is the role you want it to have. Otherwise leave this alone and set it up on the device that should be the admin.":
    "در هر خانواده فقط یک دستگاه باید مدیر هم‌گام‌سازی باشد: همان دستگاهی که تغییرهای پیشنهادی دستگاه‌های جفت‌شده را بررسی و تایید می‌کند. این دستگاه را فقط وقتی مدیر کنید که همین نقش را برایش می‌خواهید. در غیر این صورت این بخش را رها کنید و تنظیم را روی دستگاهی انجام دهید که باید مدیر باشد.",
  "Set up this device as the admin": "این دستگاه را به عنوان مدیر تنظیم کن",
  "Admin passphrase (separate from your vault password)":
    "عبارت عبور مدیر (جدا از رمز عبور گاوصندوق)",
  "Confirm passphrase": "تکرار عبارت عبور",
  "Setting up...": "در حال تنظیم...",
  "Set Up Admin": "تنظیم مدیر",
  "Enter the admin passphrase to generate a pairing code.":
    "برای ساختن کد جفت‌سازی، عبارت عبور مدیر را وارد کنید.",
  "Pair a New Device": "جفت کردن دستگاه تازه",
  "That code expired. Generate a new one.":
    "آن کد منقضی شد. کد تازه بسازید.",
  "Scan the code on the other device to pair it. The code is valid for 5 minutes.":
    "برای جفت شدن، کد را روی دستگاه دیگر اسکن کنید. کد ۵ دقیقه اعتبار دارد.",
  "Admin passphrase": "عبارت عبور مدیر",
  "Generate Code": "ساخت کد",
  "Expires in {seconds}s": "{seconds} ثانیه تا انقضا",
  "Paired. This device is now a trusted member of that admin.":
    "جفت شد. این دستگاه حالا عضو مورد اعتماد آن مدیر است.",
  "Could not access the camera: {error}":
    "دسترسی به دوربین ممکن نشد: {error}",
  "Join by Scanning a QR Code": "پیوستن با اسکن کد QR",
  "Point this device's camera at the pairing code shown on the admin device.":
    "دوربین این دستگاه را به کد جفت‌سازی که روی دستگاه مدیر نمایش داده شده بگیرید.",
  "Call this device": "نام این دستگاه",
  "Start Camera": "روشن کردن دوربین",
  "Looking for a code...": "در جست‌وجوی کد...",
  "Enter the origin device's address (ip:port). It isn't currently discovered on this network.":
    "نشانی دستگاه مبدا (ip:port) را وارد کنید. این دستگاه الان در شبکه پیدا نمی‌شود.",
  "Enter the admin passphrase to sign this approval.":
    "برای امضای این تایید، عبارت عبور مدیر را وارد کنید.",
  "New entry": "ورودی تازه",
  "Entry update": "ویرایش ورودی",
  "Entry deletion": "حذف ورودی",
  "{tier} tier": "سطح {tier}",
  "from {device}": "از {device}",
  "device {id}...": "دستگاه {id}...",
  "Entry ID {id}... Content isn't visible here. Approving means you trust this device to make this change, not that you reviewed what it contains.":
    "شناسه ورودی {id}... محتوا اینجا دیده نمی‌شود. تایید یعنی به این دستگاه برای انجام این تغییر اعتماد می‌کنید، نه این که محتوایش را بررسی کرده‌اید.",
  Approve: "تایید",
  Reject: "رد کردن",
  "Origin device address (ip:port)": "نشانی دستگاه مبدا (ip:port)",
  "Signing...": "در حال امضا...",
  "Confirm approval": "تایید نهایی",

  // Sync conflicts panel
  "These are approved edits from paired devices that couldn't be applied automatically because this device's copy had already changed since the edit was proposed. Pick which version to keep. The other one is discarded. A conflict in a tier that is not unlocked yet will not appear here. Unlock that tier and come back.":
    "این‌ها ویرایش‌های تاییدشده از دستگاه‌های جفت‌شده هستند که خودکار اعمال نشدند، چون نسخه این دستگاه از زمان پیشنهاد ویرایش تغییر کرده بود. انتخاب کنید کدام نسخه بماند. نسخه دیگر کنار گذاشته می‌شود. تعارضی که سطحش هنوز باز نشده اینجا دیده نمی‌شود. آن سطح را باز کنید و برگردید.",
  "No unresolved conflicts right now.": "الان تعارض حل‌نشده‌ای نیست.",
  'This entry no longer exists on this device. Only "Discard incoming" is available.':
    "این ورودی دیگر روی این دستگاه نیست. فقط «حذف نسخه دریافتی» در دسترس است.",
  "This device": "این دستگاه",
  Incoming: "دریافتی",
  "Hide password": "پنهان کردن رمز عبور",
  "Show password": "نمایش رمز عبور",
  "Keep this device's version": "نسخه این دستگاه بماند",
  "Keep incoming version": "نسخه دریافتی بماند",
  "Discard incoming": "حذف نسخه دریافتی",
  // Pinning, custom fields, clipboard
  "Pin to top": "سنجاق به بالا",
  Unpin: "برداشتن سنجاق",
  "Delete field": "حذف فیلد",
  'Delete the "{label}" field?': "فیلد «{label}» حذف شود؟",
  "Custom field: {label}": "فیلد سفارشی: {label}",
  Pinned: "سنجاق‌شده",
  "Custom fields": "فیلدهای سفارشی",
  Privacy: "حریم خصوصی",
  "Clear clipboard after": "پاک کردن کلیپ‌بورد پس از",
  "Copied secrets are removed from the clipboard after this many seconds.":
    "مقادیر محرمانه کپی‌شده پس از این تعداد ثانیه از کلیپ‌بورد پاک می‌شوند.",
  "Clipboard clear delay in seconds": "تأخیر پاک شدن کلیپ‌بورد بر حسب ثانیه",
  "Set 0 to never clear the clipboard automatically.":
    "برای اینکه کلیپ‌بورد هرگز خودکار پاک نشود، ۰ بگذارید.",
  "Custom width": "عرض سفارشی",
  "Custom height": "ارتفاع سفارشی",
};
