# diaPilot Early-User Feedback Plan

## Goal

Learn whether the first 50–100 public users can safely and reliably create an account, organize medications, log use, receive expected reminders, and trust that their local data remains attached only to their account. This is not a clinical study and should not collect unnecessary health information.

## What to ask people to test

1. Install and create/sign into an account using the method they prefer.
2. Add one fictional or real medication entry using only the detail they are comfortable storing locally.
3. Try planned daily, planned weekly, and as-needed patterns when relevant.
4. Log a use, add/edit a short note, and confirm it appears in history.
5. Edit a medication, finish/archive it, and—if relevant—start a replacement.
6. Enable a reminder and observe whether permission explanations and system behavior are clear. Never ask anyone to rely on the test reminder for a medically important dose.
7. Add a Home Screen or Lock Screen widget and verify that its state matches the app and clears after sign-out.
8. Switch light/dark appearance and Hebrew/English if they normally use those settings.
9. Sign out and back into the same account. If willing, use a disposable test account to check account deletion.

## Reporting route

Users should use **Settings → Support & Legal → Send Feedback**. The final production build must point this action to a monitored email address or feedback form. Offer three choices in the destination: Bug, Feature request, General feedback.

The app may prefill version/build, iOS version, and device model. It must not prefill medication names, doses, notes, account identifiers, or other health information.

## What to request in a bug report

- Feedback type and severity, if known.
- What the user was trying to do.
- What happened and what they expected.
- Whether it happens every time.
- Approximate local date/time of the problem.
- App version/build, iOS version, and device model.
- Sign-in method (email, Apple, or Google), but never a password or authentication code.
- A screenshot only if it contains no medication, dose, note, email, or other private information—or after the user has deliberately redacted it.

Do not request diagnosis, glucose readings, prescriptions, full medication lists, Apple/Google credentials, Supabase IDs, or identity documents.

## Severity

- **P0 / hotfix immediately:** crash or launch loop affecting real users; one account can see or mutate another account's records; data disappears/corrupts after a normal action; sign-out still shows protected app/widget data; account deletion removes the wrong account or reports success without deleting; core add/log path is broadly unusable; a security secret is exposed.
- **P1 / prioritize for the next update:** one auth provider repeatedly fails; reminders are broadly not scheduled as configured; a common medication edit/archive/replacement flow is wrong but recoverable; serious Hebrew/RTL, accessibility, or small-screen blocking issue; support/legal link failure after production configuration.
- **P2 / backlog:** isolated visual polish, wording preference, non-blocking animation/layout issue, or feature request.

## Minimal issue template

```text
Type: Bug / Feature request / General feedback
Severity: Blocking / Serious / Minor / Not sure
What I was trying to do:
What happened:
What I expected:
Does it happen again?:
Approximate date/time:
Sign-in method: Email / Apple / Google
App version/build:
iOS version and device:

Please do not include passwords, sign-in codes, medication lists, doses, glucose data, or other health details.
```

## First 50–100 users: watch list

- Crash-free launches and any SwiftData/container initialization failures.
- Sign-up verification completion and repeated Apple/Google callback failures.
- Session restoration after app termination and after network interruption.
- Account-switch reports, unexpected empty medication lists, or stale widget snapshots.
- Add/edit/log success, duplicate logs, wrong dates/time zones, weekly weekday mistakes, and note persistence.
- Reminder authorization rate, scheduling failures, 23:00 check-in accuracy, expiration reminder timing, and confusion between a notification and a system alarm.
- Widget empty/loading/finished states and deep links.
- Delete-account completion by auth provider, especially Apple reauthentication/revocation.
- Hebrew RTL or localization keys appearing verbatim.
- Support response time and repeated themes; count reports without creating health profiles.

Maintain a release-health sheet with only issue ID, app version, platform/device, category, severity, status, and anonymized technical summary. Do not copy user medication content into triage unless strictly necessary and knowingly supplied.

## Immediate hotfix triggers

Stop promotion and prepare a hotfix when any of these is confirmed:

- cross-account data exposure or mutation;
- protected data visible before sign-in or after sign-out;
- repeatable loss/corruption of medication or log data;
- repeatable crash in launch, authentication, medication creation, or logging;
- account deletion affecting the wrong user or leaving the user believing deletion succeeded when it did not;
- a committed or remotely exposed production secret;
- widespread reminder scheduling that contradicts the saved schedule in a way users could reasonably rely on.

For reminder-only incidents, tell affected users not to rely on diaPilot and to use another reminder method until corrected.

## Community launch copy — English

> diaPilot is now available free on the App Store: [APP STORE LINK]
>
> This is an early public version for organizing medications, insulin pens, dose logs, dates, reminders, notes, and widgets. I'm looking for real-world feedback from people in the diabetes community—especially bug reports, confusing moments, and practical suggestions.
>
> You can send feedback from Settings in the app. Please avoid including medication, dose, glucose, or other private health details unless they are essential to explain a problem.
>
> diaPilot is a tracking and reminder tool. It does not provide medical advice, calculate doses, monitor emergencies, or replace a healthcare professional. Reminders may not always be delivered, so please do not rely on the app as your only reminder.

## Community launch copy — Hebrew

> diaPilot זמינה עכשיו בחינם ב-App Store: [קישור ל-App Store]
>
> זו גרסה ציבורית מוקדמת לארגון תרופות, עטי אינסולין, רישומי מנות, תאריכים, תזכורות, הערות ווידג׳טים. אשמח לקבל משוב מהשטח מקהילת הסוכרת — במיוחד דיווחים על תקלות, דברים לא ברורים והצעות מעשיות.
>
> אפשר לשלוח משוב דרך ההגדרות באפליקציה. אנא הימנעו מצירוף פרטי תרופות, מנות, ערכי סוכר או מידע בריאותי פרטי אחר, אלא אם הוא חיוני להסבר התקלה.
>
> diaPilot היא כלי למעקב ולתזכורות. היא אינה מספקת ייעוץ רפואי, אינה מחשבת מינונים, אינה מנטרת מצבי חירום ואינה מחליפה איש מקצוע רפואי. תזכורות לא תמיד נמסרות, ולכן אין להסתמך על האפליקציה כתזכורת היחידה.
