# FitTrack

A personal iOS 17+ fitness and nutrition tracker. SwiftUI + SwiftData (everything stays on the device), HealthKit (read-only), and the Claude API for personalized workout plans and meal estimates.

## Features
| Tab | What it does |
|---|---|
| **Today** | Calories left (including 50% of Apple Health active energy, configurable), macro rings and bars, daily goals checklist (protein, 8k steps, water glasses, workout done, all meals logged, custom), streak counter, steps and workouts from Apple Health |
| **Food** | Log by meal in a few seconds: one-tap favorites and recent foods, autocomplete from saved foods, calories worked out from macros, "describe your meal" estimate from Claude that you review before saving, undo |
| **Workouts** | Claude-generated weekly plan (strict JSON schema, validated in the app). Goal-specific programming. Session screen with set check-offs, weight and reps, "last time" hints and a rest timer. Regenerate, plus a weekly check-in that proposes an adjusted plan for you to accept |
| **Progress** | Weight chart: 7-day moving average against your goal line (Swift Charts), Apple Health weights imported automatically, weekly summary (average calories, goal adherence %, workouts, weight change) |
| **Settings** | Profile and goals (recalculates targets), units toggle, daily goals editor, water, calorie add-back, workout reminder time (default 6 PM), Apple Health, Claude API key (Keychain), delete all data |

## Build (Mac)
Requirements: macOS with **Xcode 16 or later** and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The `.xcodeproj` is generated from `project.yml` and isn't committed.

```bash
brew install xcodegen
cd FitTrack
xcodegen generate
open FitTrack.xcodeproj
```

Run the tests with ⌘U in Xcode, or from the command line (use any simulator listed by `xcrun simctl list devices`):
```bash
xcodebuild -scheme FitTrack -destination 'platform=iOS Simulator,name=iPhone 16' test
```

The simulator has no Apple Watch data, so HealthKit numbers stay at 0 there. Every screen has SwiftUI previews with sample data (`Preview Content/PreviewData.swift`).

## Run it on your iPhone
1. **Set your bundle ID and team.** In `project.yml`, change `com.example.fittrack` to something unique to you (e.g. `com.yourname.fittrack`) and run `xcodegen generate` again. In Xcode, select the **FitTrack** project → **FitTrack** target → **Signing & Capabilities**:
   - Tick **Automatically manage signing**.
   - **Team:** pick your Apple ID. If it isn't listed, go to Xcode → Settings → Accounts → **+** → Apple ID and sign in. A free Apple ID shows up as "Your Name (Personal Team)".
   - Check that **HealthKit** appears under the capabilities (it comes from `FitTrack.entitlements`).
2. **Connect the iPhone** with a USB cable and unlock it. Tap **Trust** on the "Trust This Computer?" prompt and enter your passcode.
3. **Turn on Developer Mode (iOS 16+).** On the iPhone go to **Settings → Privacy & Security → Developer Mode** and turn it on. The phone restarts. After it restarts, unlock it and tap **Turn On** to confirm. The Developer Mode option usually only appears after the phone has been connected to Xcode once. If you don't see it, do step 4 first and come back.
4. **Pick your iPhone** as the run destination in Xcode's toolbar and press **Run (⌘R)**. The first time, Xcode may spend a few minutes preparing the device ("Copying shared cache symbols").
5. **Trust your developer certificate (free Apple ID only).** If the app won't open and says "Untrusted Developer", go to **Settings → General → VPN & Device Management**, tap your Apple ID under *Developer App*, then tap **Trust**.
6. **First launch:** finish onboarding, allow Apple Health access when asked, then add your API key under **Settings → Claude API** and tap **Test connection**.

After the first install you can also run over Wi-Fi: in Xcode go to **Window → Devices and Simulators** and tick **Connect via network** while the phone is plugged in.

### Free Apple ID vs. Apple Developer Program ($99/year)
| | Free Apple ID (Personal Team) | Apple Developer Program |
|---|---|---|
| Cost | Free | $99/year |
| How long an install lasts | **7 days.** The provisioning profile expires and the app stops opening. Plug in and press Run again to reinstall. Your data is kept as long as you don't delete the app. | **1 year** per profile. Re-sign once a year. |
| Install methods | Xcode and cable/Wi-Fi only | Xcode, **TestFlight** (install and update from your phone, builds last 90 days), App Store |
| Limits | A few sideloaded apps per device at once (3) and a limited number of new App IDs per week | No practical limits for personal use |
| Capabilities | Basic set. Some capabilities (Push Notifications, iCloud, etc.) aren't available | All capabilities |

**For this app:** the free route works if you don't mind plugging in your phone and pressing Run about once a week. The paid account removes that chore and lets you use TestFlight. FitTrack only uses *local* notifications, which work with either account.

**HealthKit and a free Apple ID:** I couldn't confirm from Apple's capability table whether personal teams can sign with HealthKit. If Xcode shows a signing error mentioning HealthKit, either use a paid account or delete the two `com.apple.developer.healthkit` lines under `entitlements` in `project.yml` and regenerate. The app still runs without them; steps, active energy, Watch workouts and Health weights just stay empty, and you check off workouts by hand.

## Web app (PWA): use FitTrack on any phone without Xcode

The `web/` folder is a Progressive Web App version of FitTrack with the same features and rules: the same targets, goals, streak, Claude plans and meal estimates, session logging with a rest timer, and the weight chart. It's plain HTML, CSS and JavaScript with no build step. It works offline, and data is stored on the device in IndexedDB.

### Run it locally

```bash
cd web && python3 -m http.server 8000
```

Open http://localhost:8000. Service workers run on `localhost` without HTTPS.

### Put it on your iPhone

A PWA must be served over **HTTPS** to install. The easiest free option is GitHub Pages:

1. Push this repo to GitHub.
2. Go to **Settings → Pages**, choose **Deploy from a branch**, pick `main` and the `/ (root)` folder, then save.
3. Open `https://naffjazz.github.io/FitTrack/` in **Safari** on your iPhone (it forwards to `/web/`). Add to Home Screen from the `/web/` page so the app installs with the right start page.
4. Tap **Share → Add to Home Screen → Add**.
5. Open FitTrack from the Home Screen icon. It runs full screen, like an app.

Any static host works too: Netlify, Cloudflare Pages, or Vercel. Point it at the `web/` folder.

### Differences from the iOS app

| | iOS app | PWA |
|---|---|---|
| Steps, active calories, workouts | Read from HealthKit automatically | Typed in on Today (browsers can't read HealthKit) |
| API key storage | Keychain | Browser storage on this device only (never in the code or repo) |
| 6 PM workout reminder | Scheduled notification | Shown when the app is open or reopened after that time; web apps can't schedule background alarms without a push server |
| Data | SwiftData | IndexedDB. Use **Settings → Export backup** now and then, since Safari can clear data for sites you haven't opened in a while |
| Install | Xcode, re-signing every 7 days on a free Apple ID | Add to Home Screen, no expiry |

### Updating

The service worker caches the app for offline use. After changing any file in `web/`, bump `VERSION` in `web/sw.js`. Open apps then show an **Update** banner.

### Tests

```bash
cd web && npm test
```

These are Node's built-in test runner tests for the calculator, goals and streaks, weight trend, plan validation and the Claude client. They need no dependencies.

## Architecture
MVVM with SwiftData. Views read with `@Query`; writes and logic live in view models and services.
```
FitTrack/
  App/            FitTrackApp, RootView (onboarding gate + 5 tabs)
  Models/         UserProfile, FoodEntry, FoodItem, GoalDefinition, DailyLog,
                  WorkoutPlan (+ WeeklyPlan JSON types), WorkoutSession, WeightEntry
  Services/       NutritionCalculator, ClaudeService, KeychainService, HealthKitService,
                  NotificationService, WorkoutPlanSchema (+ validator), PlanPromptBuilder,
                  GoalEvaluator (+ streaks), WeightAnalytics, WeeklySummary, repositories
  ViewModels/     Profile form, Add food, Meal estimate, Today, Workout plan, Workout session, Progress
  Views/          Today/, Food/, Workouts/, Progress/, Settings/, Onboarding/, Components/
  Preview Content/PreviewData.swift
FitTrackTests/    calculator, units, goals and streaks, plan schema and validation, weight analytics
```

## Claude API
- All calls go through `Services/ClaudeService.swift`: Messages API over `URLSession` (there's no official Swift SDK), model `claude-sonnet-5-5`, `anthropic-version: 2026-10-21`.
- **Structured outputs:** `output_config.format` with a strict JSON schema (`WorkoutPlanSchema`), so the reply always matches the schema. `WorkoutPlanValidator` then checks what the schema can't express (weekdays match your schedule, rep ranges, session length, no external load on a bodyweight plan). If a check fails, the app asks Claude once to fix the plan.
- **Refusal fallback:** requests send `fallbacks: "default"` with the `server-side-fallback-2026-07-01` beta header, so a declined request is retried server-side on a fallback model. A remaining refusal shows as an error.
- Retries for 429/5xx (respecting `retry-after`), typed errors with plain-language messages, and a loading state.
- The API key is stored in the Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). It's never in the source code or the repo.
- Cost: each plan or meal estimate is one or two requests. Check pricing at anthropic.com/pricing.

## How targets are calculated
- **BMR:** Mifflin-St Jeor. **TDEE** = BMR × activity factor (1.2 to 1.9).
- **Pace:** loss capped at 1% of body weight per week (Helms 2014, PMID 24864135). Gain capped at 0.5 / 0.375 / 0.25% per week for beginner / intermediate / advanced (Iraki 2019, PMID 31247944). 1 kg ≈ 7,700 kcal.
- **Floor:** never below 1,500 kcal (men) or 1,200 kcal (women). If your goal date needs a faster pace, the app warns you and suggests the earliest safe date.
- **Protein:** 2.2 g/kg of goal weight when cutting, 2.0 g/kg for recomp, 1.8 g/kg when gaining, 1.6 g/kg at maintenance (Morton 2018, PMID 28698222; ISSN 2017, PMID 28642676). Capped at 40% of calories.
- **Fat:** about 27% of calories, at least 0.5 g/kg. **Carbs** fill the rest.
- Targets are recalculated whenever your weight changes (manual log or Apple Health).

## Known limits
- **Workout reminders** are scheduled ahead for training days and cancelled when the app sees a workout. If you finish a Watch workout and don't open FitTrack before the reminder time, the reminder still fires. Fixing that would need HealthKit background delivery.
- Goal status for past days is fixed when the app last refreshed them. The app re-checks yesterday on every refresh.
