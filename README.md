# paperpilot

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Firebase / AI notes (2026-12-14)

- Project `paperpilot-22c1e` (Spark free, no billing). Google
  sign-in and Firebase AI Logic (free Gemini Developer API)
  enabled. `android/app/google-services.json` is committed;
  the app initializes with explicit `FirebaseOptions`
  (`lib/firebase_options.dart`) instead of the google-services
  Gradle plugin (AGP 9 compatibility unproven).
- App Check for AI Logic is Basic-Unenforced/monitoring and
  **auto-enforces 2027-01-21** — register Play Integrity (or
  keep monitoring) before then, or AI calls will start failing.
  No App Check provider is in the app on purpose: a debug
  provider self-blocks release builds.
- AI generation is capped at 20/day per device
  (`AppProvider.aiDailyCap`) because the free Gemini quota is
  shared across the whole project.
