# diaPilot Privacy Policy

**Effective date:** [EFFECTIVE DATE]

**App provider:** [OWNER OR LEGAL ENTITY]

This Privacy Policy explains how diaPilot handles information when you use the diaPilot iOS app. diaPilot helps you organize medications, record use, and schedule reminders. It does not provide medical advice, diagnosis, treatment, emergency monitoring, or dosing decisions.

## Information diaPilot handles

### Account information

When you create or use an account, diaPilot and its authentication provider process:

- a Supabase account identifier;
- your email address;
- your name or display name, if you provide one or an authentication provider supplies it;
- your chosen sign-in method and authentication metadata needed to keep you signed in and protect the account; and
- email-verification, session, password-reset, and account-security information.

You may authenticate with email and password, Sign in with Apple, or Google. Apple or Google may give diaPilot a relay email or limited profile information according to the choices you make with that provider.

### Medication information stored on your device

The current version stores medication records on your device using Apple SwiftData. These records may include medication names, medication or pen details, opening and expiration dates, planned or as-needed patterns, daily or weekly schedules, reminder choices, dose/use logs, timestamps, and notes you enter.

The current app does **not** upload these medication records, dose logs, or notes to Supabase. They remain in the app's local data store unless you delete them, delete the account through the app, or remove the app and its data from the device. Signing out hides the records and preserves them locally for the same account if it later signs in again.

### Widgets and notifications

To provide Home Screen and Lock Screen widgets, diaPilot writes a limited snapshot to an Apple App Group container shared with its widget extension. A snapshot may include the signed-in account identifier, medication display names, presentation identifiers, routine status, and expiration-related state. The snapshot uses iOS file protection, is refreshed as the app changes, and is cleared when the user signs out or account access is deactivated.

Reminder and alarm schedules are created on your device using Apple's notification and, where supported, AlarmKit services. diaPilot reads the system authorization state needed to know whether these features are available. The app does not upload your notification settings to diaPilot servers. Reminder text is intentionally generic and does not include a medication name.

### Feedback and support

If you choose to contact support or send feedback, your email or browser opens a destination configured by the app provider. The prefilled message may include the diaPilot version and build, iOS version, and device model so that a problem can be diagnosed. diaPilot does not automatically add medication or health information. Anything else you include is your choice and will be handled according to the policy of the selected support destination.

## Information diaPilot does not currently collect

The current version does not include advertising, third-party analytics, third-party crash-reporting SDKs, App Tracking Transparency tracking, HealthKit access, continuous glucose monitor (CGM) integrations, location access, Contacts access, camera access, or Photos access. It does not sell personal information or use personal information for advertising.

## Why information is processed

Information is processed only as needed to:

- create, authenticate, secure, and manage your account;
- display the correct local medication records for the authenticated account;
- provide medication logging, schedules, reminders, widgets, settings, and support;
- recover access and communicate account-related messages you request; and
- prevent misuse and maintain service security and reliability.

## Where information is stored and processed

- **On your device:** medication details, logs, notes, schedules, settings, notification schedules, and widget snapshots.
- **Supabase:** account, profile, authentication, and session information. diaPilot uses Supabase as its authentication and backend processor.
- **Apple:** Sign in with Apple and Apple platform services such as notifications, AlarmKit, and WidgetKit, when you use them.
- **Google:** Google authentication, when you choose that sign-in method.
- **Support destination:** information you deliberately send through a configured email address or feedback/support website.

These providers may process information in countries outside Israel or your country of residence. Their processing is also governed by their applicable terms and privacy notices.

## Retention and deletion

Account and profile information is retained while your diaPilot account exists, subject to legal or security requirements. Local medication data is retained on the device until you delete it, delete your diaPilot account in the app, or remove the app and its data.

You can initiate permanent account deletion in **Settings → Account → Delete Account**. The deletion process removes the diaPilot account and associated Supabase profile/data that the provider is not legally required to retain, then removes that account's medication records, logs, and widget snapshot from the device and signs the app out. If deletion cannot be completed, the app keeps the account signed in and reports an error so that the operation is not silently treated as successful.

To request help with access, correction, or deletion, contact [CONTACT EMAIL OR SUPPORT URL]. Do not send medication or other health details unless they are necessary for the request.

## Security

diaPilot uses platform security controls, authenticated Supabase requests, row-level access controls for backend account/profile data, account-specific local-data boundaries, and iOS data protection for widget snapshots. No method of storage or transmission is completely secure, and this policy does not promise absolute security.

## Children's privacy

diaPilot is not directed to children under 13 and is not listed in the App Store Kids category. If local law requires a parent or guardian to consent to a minor's use of diaPilot, the minor should use the app only with that consent. Contact [CONTACT EMAIL OR SUPPORT URL] if you believe a child provided account information without required consent.

## Your choices and rights

Depending on where you live, you may have rights to access, correct, delete, restrict, or object to certain processing of personal information, and to receive a portable copy where applicable. You can edit available profile information, control system notification permissions in iOS Settings, sign out, and delete your account in the app. To make another privacy request, contact [CONTACT EMAIL OR SUPPORT URL]. Identity verification may be required before a request is completed.

## Health and emergency disclaimer

diaPilot is a personal tracking and reminder tool. Medication records, reminders, notifications, alarms, widgets, expiration estimates, and history may be incomplete, delayed, inaccurate, silenced, or unavailable. Do not use diaPilot to calculate a dose, make a treatment decision, monitor an emergency, or replace instructions from a qualified healthcare professional. For urgent or emergency help, contact local emergency services.

## Changes to this policy

This policy may be updated as diaPilot changes or legal requirements develop. The effective date above will be updated when a revised policy is published. Material changes will be communicated where required.

## Contact

Questions or privacy requests: [CONTACT EMAIL OR SUPPORT URL]

Provider/legal identity and address, if required: [OWNER OR LEGAL ENTITY AND CONTACT ADDRESS]

---

This document is a general product-policy draft based on the current diaPilot implementation and is not bespoke legal advice. The app provider should obtain appropriate legal review before publication.
