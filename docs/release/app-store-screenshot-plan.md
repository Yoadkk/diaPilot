# diaPilot App Store Screenshot Plan

## Current Apple requirements

- Upload 1–10 screenshots per localization in JPEG, JPG, or PNG format.
- Images must not have an alpha channel or transparency.
- For an iPhone-only app, provide an accepted **6.9-inch** set. Accepted portrait sizes currently include **1260 × 2736**, **1290 × 2796**, and **1320 × 2868** pixels. A 6.5-inch set is required only when no 6.9-inch set is supplied.
- diaPilot targets iPhone only (`TARGETED_DEVICE_FAMILY = 1`), so iPad screenshots are not required for this build.

Reference: [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)

## Capture rules

- Capture the exact Release candidate on an iPhone 16 Pro Max or another simulator/device producing an accepted 6.9-inch size.
- Use fictional demo data created only in a dedicated screenshot account/device store. Never use a real tester's medication or account details.
- Use the same status-bar time, language, appearance, and sample data across a localized set.
- Do not show email addresses, notification banners containing sensitive content, passwords, access tokens, debug labels, “Not configured,” or developer tools.
- Do not show HealthKit, CGM values, glucose readings, dose recommendations, emergency monitoring, or any feature the app does not implement.
- Medication artwork may be shown only from the approved in-app asset catalog. Avoid implying endorsement by a medicine manufacturer.
- Check every capture at full resolution for spelling, clipping, status indicators, and legacy “Dia Pilot”/“DiaPilot” branding. User-facing branding must read **diaPilot**.

## Safe demo data

Use a dedicated App Review/screenshot account and a freshly reset local app store. Suggested fictional, non-identifying state:

- **Long-acting insulin pen** — custom generic medication name; pen opened 3 days ago; 25 days remaining; planned daily at 22:00; reminder enabled.
- **Weekly injection** — custom generic name; planned weekly on Thursday at 20:00; next occurrence visible.
- **As-needed medication** — custom generic name; no fixed schedule; one fictional log with note “Away from home.”
- Use clearly fictional quantities solely to demonstrate UI. Do not imply that they are recommended doses.
- Set the device date so expiration and history examples remain internally consistent.

No screenshot data should be added to production defaults or a real user's account. The repository's Debug-only validation surfaces may assist asset QA, but are not a substitute for capturing the production screen flow.

## Recommended narrative

### 1. Home — at a glance

- **Capture:** Home with two current medications, one planned and one as-needed. Show days remaining and the Log action.
- **State:** No overdue/error state; dates consistent; no personal account details.
- **English headline:** Your medications at a glance
- **English subtitle:** See what is current, planned, and ending soon.
- **Hebrew headline:** התרופות שלך במבט אחד
- **Hebrew subtitle:** מה נוכחי, מה מתוכנן ומה עומד להסתיים.
- **Do not show:** “Dia Pilot,” empty developer data, real brand/dose combinations presented as advice.

### 2. Medication detail — dates and schedule

- **Capture:** Detail for the fictional long-acting pen with opened date, expected in-use expiration, and daily schedule.
- **English headline:** Keep every pen organized
- **English subtitle:** Opening, expiration, and schedule details stay together.
- **Hebrew headline:** כל עט נשאר מסודר
- **Hebrew subtitle:** פתיחה, תפוגה ולוח זמנים במקום אחד.
- **Do not show:** An impossible future/past date combination, prescriptive language, or a recommendation to use the sample schedule.

### 3. Quick dose logging

- **Capture:** Log Use sheet with medication selected, a neutral fictional amount entered, and the note field visible but free of health details.
- **English headline:** Log a dose in moments
- **English subtitle:** Add an optional note when context helps.
- **Hebrew headline:** רישום מנה בכמה רגעים
- **Hebrew subtitle:** אפשר להוסיף הערה קצרה לפי הצורך.
- **Do not show:** “Recommended dose,” calculation results, or a real person's note.

### 4. History and notes

- **Capture:** Log tab/timeline with several fictional entries across days and one harmless note.
- **English headline:** A clear history, when you need it
- **English subtitle:** Review recorded use and notes over time.
- **Hebrew headline:** היסטוריה ברורה כשצריך
- **Hebrew subtitle:** עיון ברישומים ובהערות לאורך זמן.
- **Do not show:** Claims of clinical accuracy, adherence scoring, or real medical history.

### 5. Reminders

- **Capture:** Settings → Notifications showing routine reminder explanation and sound choice; optionally pair with a generic local-notification banner in a separate composition.
- **English headline:** Reminders that fit your routine
- **English subtitle:** Daily, weekly, and priority options where iOS supports them.
- **Hebrew headline:** תזכורות שמתאימות לשגרה
- **Hebrew subtitle:** אפשרויות יומיות, שבועיות ובעדיפות לפי תמיכת iOS.
- **Do not show:** A medication name on the Lock Screen, “guaranteed alarm,” or a promise to bypass Focus/mute settings.

### 6. Widgets

- **Capture:** A real small or medium Home Screen widget plus one Lock Screen accessory widget populated from the same fictional account. Capture via the iOS widget gallery/Home Screen, not a hand-built imitation.
- **English headline:** Useful details, right on your screen
- **English subtitle:** Home Screen and Lock Screen widgets keep status close.
- **Hebrew headline:** מידע שימושי ישירות על המסך
- **Hebrew subtitle:** ווידג׳טים למסך הבית ולמסך הנעילה.
- **Do not show:** Notification content, another user's snapshot, stale signed-out data, or unsupported interactive controls.

### 7. Optional — finish and replace

- **Capture:** Replacement/current-medication flow showing a finished fictional pen and a clean start-new action.
- **English headline:** Move smoothly to the next pen
- **English subtitle:** Keep previous history while starting the current item.
- **Hebrew headline:** מעבר פשוט לעט הבא
- **Hebrew subtitle:** ההיסטוריה נשמרת כשמתחילים פריט נוכחי.
- **Do not show:** A claim that diaPilot tells the user when to change treatment.

## Overlay specification

- Final canvas: one accepted 6.9-inch size; use the same size throughout the localization.
- Keep the live app capture visually dominant and unobscured.
- Headline: 72–88 px equivalent, semibold/bold, maximum two lines.
- Subtitle: 40–50 px equivalent, regular/medium, maximum two lines.
- Maintain at least 72 px outer safe margin and generous clearance from Dynamic Island/status-bar content.
- Use diaPilot's existing teal/purple palette on a high-contrast neutral background; do not redesign the app or logo.
- Mirror composition naturally for Hebrew, but never mirror the captured iOS status bar, product artwork, or numbers.
- Export as opaque sRGB PNG or high-quality JPEG. Inspect for alpha before upload.

## Generated asset status

No current App Store-ready screenshots were generated in this sprint. Existing repository captures were taken on an iPhone 16 Pro simulator before this release pass, are 6.3-inch dimensions, and visibly contain legacy “Dia Pilot” branding. They are useful historical visual-QA evidence but must not be submitted or resampled into the App Store set.

Protected product screens cannot be captured automatically from the present clean simulator without a real Supabase session, and the UI test suite intentionally contains no mock-authentication bypass. Capturing the production RC with a dedicated fictional screenshot account is an owner action. Simulator screenshots are not real-device validation.
