// Persian strings for one group of panels. English key, Persian value.

export const faPanelsE: Record<string, string> = {
  "Recovery needs the threshold number of shares together. Fewer than that reveal nothing, even combined.":
    "برای بازیابی باید به تعداد آستانه سهم داشته باشید. کمتر از آن، حتی در کنار هم، هیچ چیزی را نشان نمی‌دهد.",

  // Security chain
  Pattern: "الگو",
  "Security Question": "پرسش امنیتی",
  "Security Q&A": "پرسش و پاسخ امنیتی",
  "Add {kind} Step": "افزودن مرحله {kind}",
  "Every step below must be answered correctly, in order, before the vault unlocks. A wrong answer at any step gives the same generic error, it never reveals which step failed.":
    "هر مرحله زیر باید به ترتیب و درست پاسخ داده شود تا گاوصندوق باز شود. پاسخ نادرست در هر مرحله همان خطای کلی را می‌دهد و مشخص نمی‌کند کدام مرحله رد شده است.",
  "This is your master password. Change it from Change Master Password.":
    "این رمز اصلی شماست. برای تغییر آن از «تغییر رمز اصلی» استفاده کنید.",
  "Password must be at least 4 characters": "رمز عبور باید حداقل ۴ نویسه باشد",
  "Draw and confirm a pattern first": "اول الگو را بکشید و تایید کنید",
  "Question and answer are required": "پرسش و پاسخ لازم است",
  "New extra password": "رمز عبور اضافی تازه",
  "Question, for example: what was your first pet's name?":
    "پرسش، مثلا نام اولین حیوان خانگی شما چه بود؟",
  Answer: "پاسخ",
  "Answers ignore case and extra spaces, but otherwise must match exactly.":
    "در پاسخ‌ها بزرگی و کوچکی حروف و فاصله‌های اضافی نادیده گرفته می‌شود، ولی بقیه باید دقیقا یکسان باشد.",
  "Add Step": "افزودن مرحله",

  // Emergency access
  "The threshold must be at least 2 and no more than the total shares.":
    "حد نصاب باید حداقل ۲ و بیشتر از تعداد کل سهم‌ها نباشد.",
  "Share {n} of {total}: {share}": "سهم {n} از {total}: {share}",
  "Emergency access splits a recovery key into several shares using Shamir's Secret Sharing. Give shares to trusted people or store them in separate safe places.":
    "دسترسی اضطراری یک کلید بازیابی را با روش تسهیم راز شامیر به چند سهم تقسیم می‌کند. سهم‌ها را به افراد مورد اعتماد بدهید یا در جاهای امن جدا نگه دارید.",
  "Recovery needs the": "بازیابی به",
  threshold: "حد نصاب",
  "number of shares together. Fewer than that reveal nothing at all, even combined.":
    "سهم با هم نیاز دارد. کمتر از آن هیچ چیزی را فاش نمی‌کند، حتی اگر با هم جمع شوند.",
  "Emergency access is active": "دسترسی اضطراری فعال است",
  "{threshold} of {total} shares required to recover":
    "برای بازیابی {threshold} سهم از {total} سهم لازم است",
  "Save these shares now, they will not be shown again":
    "همین حالا این سهم‌ها را ذخیره کنید، دیگر نشان داده نمی‌شوند",
  "Share {n}": "سهم {n}",
  "Download all shares as .txt": "دانلود همه سهم‌ها به صورت .txt",
  "Hand these {total} shares to different trusted people or keep them in different places. Any {threshold} of them together can recover this vault.":
    "این {total} سهم را به افراد مورد اعتماد مختلف بدهید یا در جاهای مختلف نگه دارید. هر {threshold} سهم با هم می‌تواند این گاوصندوق را بازیابی کند.",
  "Done, I have saved them": "تمام، ذخیره کردم",
  "Replace emergency access": "جایگزینی دسترسی اضطراری",
  "Set up emergency access": "راه‌اندازی دسترسی اضطراری",
  "Total shares": "تعداد کل سهم‌ها",
  "Required to recover": "لازم برای بازیابی",
  "Replace Shares": "جایگزینی سهم‌ها",
  "Generate Shares": "ساخت سهم‌ها",
  "Disable emergency access": "خاموش کردن دسترسی اضطراری",
  "Disable emergency access?": "دسترسی اضطراری خاموش شود؟",
  "Yes, disable": "بله، خاموش کن",

  // Theme studio
  Vault: "گاوصندوق",
  // Theme studio token groups
  Backgrounds: "پس‌زمینه‌ها",
  "Page background": "پس‌زمینه صفحه",
  "Outermost background": "بیرونی‌ترین لایه پس‌زمینه",
  "Header, sidebar, sheet": "سربرگ، نوار کنار، پنل",
  "Cards and inputs": "کارت‌ها و فیلدها",
  "Entry cards, fields": "کارت ورودی‌ها و فیلدها",
  Borders: "حاشیه‌ها",
  "Dividers and outlines": "جداکننده‌ها و خط دور",
  Text: "متن",
  "Muted text": "متن کم‌رنگ",
  "Labels and timestamps": "برچسب‌ها و زمان‌ها",
  "Text on accent": "متن روی رنگ تاکید",
  "Primary button labels": "برچسب دکمه اصلی",
  "Accent and status": "رنگ تاکید و وضعیت",
  Accent: "رنگ تاکید",
  Warning: "هشدار",
  Success: "موفق",
  Gradient: "گرادیان",
  "Gradient end": "پایان گرادیان",
};
