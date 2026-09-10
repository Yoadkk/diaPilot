# diaPilot App Store Metadata

Prepared against the current repository and Apple's published App Store Connect limits on 4 September 2026.

## Name

**diaPilot** (8 characters; Apple limit: 30)

The installed display name is also `diaPilot`.

## Subtitle

**English:** Medication Log & Reminders (26 characters)

**Hebrew:** מעקב ותזכורות לתרופות (21 characters)

Both are within Apple's 30-character limit. The wording describes tracking and reminders without implying diagnosis, dosing guidance, or guaranteed adherence.

## Promotional text

Apple limit: 170 characters.

**English (155 characters):**

> Keep medications, schedules, doses, notes, expiration dates, reminders, and widgets organized in one calm place—especially useful for diabetes medications.

**Hebrew (121 characters):**

> ארגון תרופות, לוחות זמנים, מנות, הערות, תאריכי תפוגה, תזכורות ווידג׳טים במקום אחד רגוע וברור—שימושי במיוחד לתרופות סוכרת.

## Full description — English

diaPilot is a calm, practical place to keep medication routines organized—especially for people managing diabetes medications.

Keep track of current medications and insulin pens, when each one was opened, and when it is expected to end or reach its in-use expiration. Record doses as they happen, add a note when useful, and review your history later.

With diaPilot you can:

• Organize medications and insulin pens
• Track opening and expiration dates
• Record doses and optional notes
• Use planned daily or weekly schedules
• Track as-needed medication without a routine schedule
• Receive medication, missed-routine, and medication-ending reminders
• Choose priority reminders where supported by iOS
• See useful information in Home Screen and Lock Screen widgets
• Keep each signed-in account's medication records separated on the device
• Use the app in English or Hebrew, with light and dark appearance support

Your medication records and dose history stay in diaPilot's local data store on your device in this version. Account authentication is provided through Supabase, with email/password, Sign in with Apple, and Google sign-in options.

Important: diaPilot is a personal tracking and reminder tool. It does not provide medical advice, calculate doses, diagnose conditions, monitor emergencies, or replace instructions from a qualified healthcare professional. Reminders and notifications may be delayed, silenced, or unavailable. For urgent help, contact local emergency services.

## Full description — Hebrew

diaPilot היא מקום רגוע ומעשי לארגון שגרת התרופות — שימושי במיוחד לאנשים המנהלים טיפול בתרופות לסוכרת.

אפשר לעקוב אחר תרופות ועטי אינסולין נוכחיים, מתי כל פריט נפתח ומתי הוא צפוי להסתיים או להגיע לתום תקופת השימוש לאחר הפתיחה. אפשר לתעד מנות בזמן אמת, להוסיף הערה לפי הצורך ולעיין בהיסטוריה בהמשך.

עם diaPilot אפשר:

• לארגן תרופות ועטי אינסולין
• לעקוב אחר תאריכי פתיחה ותפוגה
• לתעד מנות והערות אופציונליות
• להגדיר לוח מתוכנן יומי או שבועי
• לעקוב אחר תרופה לפי צורך ללא לוח קבוע
• לקבל תזכורות לתרופה, לשגרה שלא תועדה ולתרופה שעומדת להסתיים
• לבחור תזכורות בעדיפות במכשירים שבהם iOS תומך בכך
• לראות מידע שימושי בווידג׳טים במסך הבית ובמסך הנעילה
• לשמור הפרדה בין רשומות התרופות של חשבונות שונים במכשיר
• להשתמש באפליקציה בעברית או באנגלית ובמראה בהיר או כהה

בגרסה זו רשומות התרופות והיסטוריית המנות נשארות במאגר המקומי של diaPilot במכשיר. אימות החשבון מתבצע באמצעות Supabase, עם דוא״ל וסיסמה, Sign in with Apple או Google.

חשוב: diaPilot היא כלי אישי למעקב ולתזכורות. היא אינה מספקת ייעוץ רפואי, אינה מחשבת מנות, אינה מאבחנת מצבים, אינה מנטרת מקרי חירום ואינה מחליפה הנחיות של איש מקצוע רפואי מוסמך. תזכורות והתראות עלולות להתעכב, להיות מושתקות או לא להיות זמינות. במקרה דחוף יש לפנות לשירותי החירום המקומיים.

## Keywords

Apple limit: 100 **bytes**, comma separated. Do not repeat the app name or company name.

**English (74 bytes):**

`medication,reminder,insulin,diabetes,dose,pen,tracker,schedule,log,history`

**Hebrew (83 UTF-8 bytes):**

`תרופות,תזכורת,אינסולין,סוכרת,מנה,עט,מעקב,יומן`

## What's New

Apple does not provide the What's New field for the first App Store version. Keep this copy for the first update:

**English:**

> diaPilot's first public release brings medication and insulin-pen tracking, planned and as-needed dose logs, opening and expiration dates, reminders, notes, widgets, account separation, and English and Hebrew support.

**Hebrew:**

> הגרסה הציבורית הראשונה של diaPilot כוללת מעקב אחר תרופות ועטי אינסולין, רישום מנות מתוכננות ולפי צורך, תאריכי פתיחה ותפוגה, תזכורות, הערות, ווידג׳טים, הפרדה בין חשבונות ותמיכה בעברית ובאנגלית.

## URLs

- **Support URL — required:** a public HTTPS page where users can obtain help and contact the app provider. Publish a small support page with contact/feedback instructions and configure the same destination in `Release.xcconfig`.
- **Privacy Policy URL — required:** a public HTTPS page containing the finalized privacy policy. It must also remain reachable from Settings in the submitted build.
- **Marketing URL — optional:** use the public diaPilot product page if one exists. Do not create a placeholder solely for submission.
- **Privacy Choices URL — optional:** a public page explaining access/correction/deletion choices can be useful; the privacy-policy page may cover these topics.

Do not submit placeholder URLs. Settings deliberately shows “Not configured” until real values are supplied.

## Categories

- **Primary: Medical.** Medication and insulin-pen tracking is the app's direct, specific purpose. The metadata consistently frames diaPilot as an organizational tool rather than a diagnosis or treatment product.
- **Secondary: Health & Fitness.** This is appropriate for the broader wellness/reminder context, but less precise as the primary category.

Apple now asks apps in Medical or Health & Fitness categories to declare regulated-medical-device status for the EU/EEA, UK, and US. Based on the current code and claims, answer **No** unless the owner has obtained or self-certified a regulated status. This is an owner/legal decision, not a code determination.

## Age rating recommendation

Answer the current questionnaire from the actual build:

- In-app controls: none.
- Capabilities: no user-to-user content, messaging, social media, ads, unrestricted web access, or loot boxes. External legal/support links are fixed destinations, not unrestricted browsing.
- Mature themes, violence, sexuality, profanity, gambling, alcohol/tobacco/drugs: none. Medication references are not recreational drug content.
- Medical or wellness: **Health and wellness topics — yes.** For “Medical or Treatment Information,” choose **infrequent** if the questionnaire treats medication names/schedules/disclaimers as treatment information; choose frequent only if Apple's examples explicitly make routine medication-record content frequent. diaPilot does not provide treatment instructions.
- Override / Made for Kids: Not Applicable; do not select Kids category.

Expected current global outcome is likely **9+** for health and wellness topics, but App Store Connect calculates the final rating. If “infrequent medical or treatment information” is selected, the current system may calculate **13+**. Record the generated rating; do not override it downward.

## Copyright

`2026 [OWNER OR LEGAL ENTITY]`

Replace the placeholder with the exact legal name shown in the Apple Developer account or the rights-holding entity.

## Apple references

- [App information limits](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/)
- [Platform version information and text limits](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)
- [Age rating values](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions)
- [Regulated medical device declaration](https://developer.apple.com/help/app-store-connect/manage-app-information/declare-regulated-medical-device-status)
