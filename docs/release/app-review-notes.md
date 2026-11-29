# diaPilot App Review Information

## Contact fields

- First name: [OWNER ACTION]
- Last name: [OWNER ACTION]
- Phone: [OWNER ACTION]
- Email: [OWNER ACTION]

Use details monitored during review. Do not commit personal credentials or private contact details to the repository.

## Sign-in information

**Sign-in required:** Yes. The app intentionally hides all medication content until Supabase restores or creates an authenticated session.

**Recommended reviewer access:** create a dedicated, email-verified App Review account in the production Supabase project and enter those credentials only in App Store Connect's secure review fields.

- Username/email: [ENTER ONLY IN APP STORE CONNECT]
- Password: [ENTER ONLY IN APP STORE CONNECT]

The account may begin empty. A reviewer can add a sample medication and record a dose without needing any external hardware. Ensure email confirmation has already been completed and do not enable MFA or another dependency the reviewer cannot access.

Sign in with Apple is also available through Apple's native authorization sheet. Google sign-in uses Supabase's browser-based OAuth flow and returns through the `diapilot://auth-callback` callback. The dedicated email/password reviewer account is the most deterministic review path.

## Notes to App Review — paste-ready

> diaPilot is a free medication organization, dose-logging, and reminder app, initially focused on diabetes medications and insulin pens. It is not a medical device, does not calculate insulin or medication doses, does not diagnose or treat a condition, does not read glucose or HealthKit data, and is not intended for emergency monitoring.
>
> Sign-in is required so local medication records can be separated by the authenticated Supabase user ID. Before authentication, medication views are not shown. The submitted review account starts with no health information; please create a fictional sample medication if you wish to test the workflow.
>
> Suggested review path: sign in with the credentials supplied above → Home → Add Medication → choose or enter a medication → configure planned or as-needed use → save → open the medication → Log Use. Notes are optional. Archive/finish and replacement actions are available from medication details/history. Account deletion is in Settings → Account → Delete Account.
>
> Medication records, dose logs, schedules, and notes remain in the app's local SwiftData store in this version; they are not synchronized to Supabase. Supabase is used for account authentication and profile data. Account-specific repository queries and mutations are scoped to the authenticated UUID. Signing out deactivates the local data session and clears widget snapshots and pending diaPilot reminders/alarms.
>
> Notifications are used for planned daily/weekly medication reminders, a 23:00 check-in when an expected planned medication has no log, and a day-before in-use expiration reminder. Permission is requested in context when the user enables reminder behavior; denial does not prevent use of the app. Notification text is generic and does not reveal a medication name. On iOS 26+, priority reminders may use AlarmKit when authorized; otherwise the app uses a time-sensitive local notification. System permissions, Focus, mute state, and iOS behavior always control delivery.
>
> The app includes small and medium Home Screen widgets and Lock Screen accessory widgets. They show a protected, limited snapshot of current medication status and deep-link into the main app. The snapshot is cleared on logout.
>
> Privacy Policy and Terms of Use are available from Settings. Support and feedback destinations are also in Settings. diaPilot does not include ads, analytics, third-party crash reporting, tracking, HealthKit, CGM integrations, camera, Photos, Contacts, or location access.
>
> No accessory, prescription, glucose monitor, or special environment is required for review.

## Reviewer verification before submission

Before adding the build for review, the owner must verify on the exact uploaded production build that:

1. the supplied reviewer account signs in without email/MFA intervention;
2. Apple and Google provider buttons do not report a configuration error;
3. the production Supabase project and `delete-account` Edge Function are live;
4. the Privacy, Terms, Support, and Feedback links open public production destinations;
5. a newly installed app can add a fictional medication, log a dose, sign out, sign back in, and delete its test account; and
6. backend services remain enabled for the entire review period.

## Attachments / special explanations

- No real patient or tester data should be placed in the reviewer account.
- No real prescription or dose should be included in screenshots or notes.
- If Apple asks about regulated-medical-device status, explain that the present version is an organizational/reminder tool and makes no diagnosis, dosing, physiological measurement, monitoring, prevention, or treatment claim.
