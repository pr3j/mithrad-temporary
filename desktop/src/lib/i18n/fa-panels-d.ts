// Persian strings for one group of panels. English key, Persian value.
// Covers FamilyVaultsPanel, ParentalControlsPanel and DuressSuffixPanel.

export const faPanelsD: Record<string, string> = {
  // Family vaults
  Vaults: "گاوصندوق‌ها",
  "New vault": "گاوصندوق تازه",
  "New Vault": "گاوصندوق تازه",
  "No vaults found.": "گاوصندوقی پیدا نشد.",
  active: "فعال",
  "Each vault is a": "هر گاوصندوق یک فایل رمزنگاری‌شده",
  "completely independent": "کاملا مستقل",
  "encrypted file with its own master password, auth chain, and Seed B. Switching vaults locks the current one first. Deleting a vault permanently removes the file, make sure you have a backup.":
    "با رمز اصلی، زنجیره احراز هویت و Seed B مخصوص خودش است. جابه‌جایی بین گاوصندوق‌ها اول گاوصندوق فعلی را قفل می‌کند. حذف یک گاوصندوق فایل آن را برای همیشه پاک می‌کند، پس پشتیبان داشته باشید.",
  "Switch to this vault": "رفتن به این گاوصندوق",
  Rename: "تغییر نام",
  "Delete forever?": "برای همیشه حذف شود؟",
  Colour: "رنگ",
  "Vault name (e.g. Family, Work, Kids)":
    "نام گاوصندوق (مثلا خانواده، کار، بچه‌ها)",
  "Mark as admin vault": "به عنوان گاوصندوق مدیر علامت بزن",
  "(cosmetic crown badge only)": "(فقط نشان تاج ظاهری است)",
  "Creating...": "در حال ساخت...",
  "This registers a new vault slot and switches to it. You'll be asked to set up a master password on the next step (the create-vault flow runs automatically).":
    "این کار یک جایگاه گاوصندوق تازه می‌سازد و به آن جابه‌جا می‌شود. در مرحله بعد باید رمز اصلی تعیین کنید (روند ساخت گاوصندوق خودکار اجرا می‌شود).",

  // Parental controls
  "Low (Decoy)": "پایین (طعمه)",
  "Mid (Daily)": "میانی (روزمره)",
  "High (Sensitive)": "بالا (حساس)",
  "Could not load access policy": "سیاست دسترسی بارگذاری نشد",
  "Travel mode is active": "حالت سفر فعال است",
  "Hiding: {tiers}": "پنهان: {tiers}",
  "until {time}": "تا {time}",
  "Turning off...": "در حال خاموش کردن...",
  "Turn off": "خاموش کردن",
  "Allowed hours": "ساعات مجاز",
  to: "تا",
  "Quick PIN": "پین سریع",
  "Set a 4+ digit PIN": "پین ۴ رقمی یا بیشتر بگذارید",
  Set: "ثبت",
  "PIN required to view this tier each session.":
    "برای دیدن این سطح در هر نشست پین لازم است.",
  "Travel Mode": "حالت سفر",
  "Temporarily hide selected tiers entirely, useful when crossing borders or lending your device.":
    "سطح‌های انتخاب‌شده را موقتا کامل پنهان می‌کند. برای گذر از مرز یا قرض دادن دستگاه به کار می‌آید.",
  "Until I turn it off": "تا وقتی خودم خاموش کنم",
  "24 hours": "۲۴ ساعت",
  "1 week": "۱ هفته",
  "30 days": "۳۰ روز",
  "Travel mode already active": "حالت سفر از قبل فعال است",
  "Applying...": "در حال اعمال...",
  "Activate Travel Mode": "فعال کردن حالت سفر",

  // Duress word and reveal gesture
  "A secret word that fires no matter where it appears in the unlock field, start, middle, or end. The REST of the input must be your real master password: the word executes your chaos sequence (swaps physically exchange tiers, wipes truly destroy that tier), then the vault opens normally. Nothing on screen looks suspicious.":
    "یک کلمه محرمانه که هر جای فیلد باز کردن بیاید کار می‌کند: اول، وسط یا آخر. بقیه ورودی باید رمز اصلی واقعی شما باشد. این کلمه توالی آشوب را اجرا می‌کند (جابه‌جایی‌ها محتوای سطح‌ها را واقعا عوض می‌کنند، پاک‌سازی‌ها آن سطح را واقعا نابود می‌کنند) و بعد گاوصندوق به‌طور عادی باز می‌شود. هیچ چیز روی صفحه مشکوک به نظر نمی‌رسد.",
  "Duress word rules": "قواعد کلمه اجبار",
  "Works:": "کار می‌کند:",
  "letters and digits only, as one unbroken word,":
    "فقط حرف و رقم، به شکل یک کلمه یکپارچه،",
  "is a valid duress word. Accented and non-Latin letters work too.":
    "یک کلمه اجبار معتبر است. حروف دارای اعراب و حروف غیرلاتین هم کار می‌کنند.",
  "Rejected:": "رد می‌شود:",
  "any symbol or separator,": "هر نماد یا جداکننده،",
  "two words": "دو کلمه",
  "The unlock field is split into words on every character that is not a letter or digit, and only whole words are matched. That is also why the word cannot be one of the words in your real password. Typing it glued inside a larger word like":
    "فیلد باز کردن روی هر کاراکتری که حرف یا رقم نیست به کلمه‌ها تقسیم می‌شود و فقط کلمه‌های کامل مقایسه می‌شوند. به همین دلیل کلمه اجبار نمی‌تواند یکی از کلمه‌های رمز اصلی شما باشد. اگر آن را چسبیده داخل کلمه بزرگ‌تری مثل",
  "will not fire it.": "بنویسید، اجرا نمی‌شود.",
  "Tip:": "نکته:",
  "symbols are still fine in your real password. When triggering, type the duress word separated by spaces (before, after, or both), one adjacent separator is consumed, everything else is kept.":
    "نمادها در رمز اصلی شما اشکالی ندارند. موقع اجرا، کلمه اجبار را با فاصله جدا کنید (قبل، بعد یا هر دو). یک جداکننده کنارش مصرف می‌شود و بقیه می‌ماند.",
  "Duress word is configured": "کلمه اجبار تنظیم شده است",
  "The word itself is never shown again once saved.":
    "خود کلمه بعد از ذخیره دیگر نشان داده نمی‌شود.",
  "Set up duress word": "تنظیم کلمه اجبار",
  "Replace duress word": "جایگزینی کلمه اجبار",
  "Current master password": "رمز اصلی فعلی",
  "New duress word (single word)": "کلمه اجبار تازه (یک کلمه)",
  "Symbols and separators aren't allowed, letters and digits only.":
    "نماد و جداکننده مجاز نیست، فقط حرف و رقم.",
  "At least 3 characters, shorter risks firing by accident while typing.":
    "حداقل ۳ کاراکتر. کوتاه‌تر ممکن است هنگام تایپ اشتباهی اجرا شود.",
  "This word is part of your real password, it would fire on every normal login.":
    "این کلمه بخشی از رمز اصلی شماست و هر ورود عادی آن را اجرا می‌کند.",
  "Valid duress word": "کلمه اجبار معتبر",
  "Confirm word": "تکرار کلمه",
  "Configure Word": "ثبت کلمه",
  "Replace Word": "جایگزینی کلمه",
  "Remove duress word": "حذف کلمه اجبار",
  "Removing this disables the duress word until you set it up again.":
    "با حذف آن، کلمه اجبار تا وقتی دوباره تنظیمش نکنید غیرفعال می‌ماند.",
  "Yes, remove it": "بله، حذف شود",
  "Enter your current master password.": "رمز اصلی فعلی را وارد کنید.",
  "Enter a duress word.": "کلمه اجبار را وارد کنید.",
  "Word and confirmation don't match.": "کلمه و تکرار آن یکسان نیستند.",
  "The duress word must be a single word, letters and digits only, no spaces or punctuation.":
    "کلمه اجبار باید یک کلمه باشد، فقط حرف و رقم، بدون فاصله و نشانه.",
  "Use at least 3 characters, anything shorter may fire by accident during normal typing.":
    "حداقل ۳ کاراکتر بگذارید. کوتاه‌تر ممکن است هنگام تایپ عادی اشتباهی اجرا شود.",
  "Your real password contains this word, every normal login would trigger the duress sequence. Choose a different word.":
    "رمز اصلی شما این کلمه را دارد و هر ورود عادی توالی آشوب را اجرا می‌کند. کلمه دیگری انتخاب کنید.",
  "Duress word configured.": "کلمه اجبار ثبت شد.",
  "Enter your current master password to disable this.":
    "برای غیرفعال کردن، رمز اصلی فعلی را وارد کنید.",
  "Duress word removed.": "کلمه اجبار حذف شد.",

  // Reveal gesture
  "With a gesture configured, a wrong master password no longer shows an error, the app opens a fresh, empty, locked vault and hides the real one (completely untouched on disk). Anyone watching sees a normal empty vault. Entering your secret gesture into the normal unlock field, it looks like just another unlock attempt, brings the real passwords back.":
    "وقتی حرکت تعریف شده باشد، رمز اصلی نادرست دیگر خطا نشان نمی‌دهد: برنامه یک گاوصندوق تازه، خالی و قفل باز می‌کند و گاوصندوق واقعی را پنهان می‌کند (روی دیسک کاملا دست‌نخورده می‌ماند). هر کسی که نگاه کند یک گاوصندوق خالی عادی می‌بیند. وقتی حرکت محرمانه را در همان فیلد باز کردن وارد کنید، طوری که مثل یک تلاش معمولی به نظر برسد، رمزهای واقعی برمی‌گردند.",
  "Reveal gesture is configured (pattern)": "حرکت آشکارسازی تنظیم شده است (الگو)",
  "Reveal gesture is configured (phrase)": "حرکت آشکارسازی تنظیم شده است (عبارت)",
  "Reveal gesture is configured (typed)": "حرکت آشکارسازی تنظیم شده است (تایپی)",
  "The gesture itself is never shown again once saved.":
    "خود حرکت بعد از ذخیره دیگر نشان داده نمی‌شود.",
  "Set up reveal gesture": "تنظیم حرکت آشکارسازی",
  "Replace reveal gesture": "جایگزینی حرکت آشکارسازی",
  "Drawn pattern": "الگوی کشیده‌شده",
  "Typed word": "کلمه تایپی",
  "Secret phrase": "عبارت محرمانه",
  "A phrase only you would know. Matching ignores case and surrounding spaces.":
    "عبارتی که فقط خودتان می‌دانید. مقایسه به بزرگی و کوچکی حروف و فاصله‌های اطراف حساس نیست.",
  Gesture: "حرکت",
  "Confirm gesture": "تکرار حرکت",
  "Configure Gesture": "ثبت حرکت",
  "Replace Gesture": "جایگزینی حرکت",
  "The gesture cannot be your master password, and cannot contain the duress word, the backend refuses both. Once set, a wrong password opens the empty decoy vault instead of showing an error, so make sure you remember the gesture before relying on it.":
    "حرکت نمی‌تواند رمز اصلی شما باشد یا کلمه اجبار را در خود داشته باشد، هسته برنامه هر دو را رد می‌کند. بعد از تنظیم، رمز نادرست به جای خطا گاوصندوق خالی طعمه را باز می‌کند، پس قبل از تکیه بر آن مطمئن شوید حرکت را به یاد دارید.",
  "Remove reveal gesture": "حذف حرکت آشکارسازی",
  "Removing this returns wrong passwords to the normal error message.":
    "با حذف آن، رمزهای نادرست دوباره پیام خطای معمول را نشان می‌دهند.",
  "Draw your gesture on the grid.": "حرکت را روی شبکه بکشید.",
  "Enter your gesture.": "حرکت را وارد کنید.",
  "Gesture and confirmation don't match.": "حرکت و تکرار آن یکسان نیستند.",
  "Reveal gesture configured.": "حرکت آشکارسازی ثبت شد.",
  "Enter your current master password to remove the gesture.":
    "برای حذف حرکت، رمز اصلی فعلی را وارد کنید.",
  "Reveal gesture removed.": "حرکت آشکارسازی حذف شد.",
};
