# FitTrack

A personal iOS 17+ fitness and nutrition tracker: SwiftUI + SwiftData (on-device), HealthKit, and the Claude API for workout plans.

## Status
- [x] Phase 1: profile and onboarding, calorie/macro math, food logging (favorites, recents), progress rings
- [ ] Phase 2: daily goals checklist, HealthKit (steps, active energy, workouts), streaks
- [ ] Phase 3: Claude workout plans, session logging, rest timer, meal estimates
- [ ] Phase 4: weight chart, weekly summary, workout reminders

## Build
The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen), so the `.xcodeproj` isn't committed.

```bash
brew install xcodegen
xcodegen generate
open FitTrack.xcodeproj
```

In Xcode, select the **FitTrack** target → **Signing & Capabilities** → choose your Team, then run on a simulator or your iPhone. Run the tests with ⌘U.

Command line:
```bash
xcodebuild -scheme FitTrack -destination 'platform=iOS Simulator,name=iPhone 16' test
```

## Folder structure
```
FitTrack/
  App/            entry point, root tab view
  Models/         SwiftData models and enums
  Services/       NutritionCalculator, FoodRepository, Units (later: ClaudeService, HealthKitService…)
  ViewModels/     @Observable form and screen state
  Views/          Today, Food, Workouts, Progress, Settings, Onboarding, Components
  Preview Content/PreviewData.swift (in-memory sample data for previews)
FitTrackTests/    unit tests for the calorie math and unit conversions
```

## How targets are calculated
- **BMR:** Mifflin-St Jeor. **TDEE** = BMR × activity factor (1.2 to 1.9).
- **Pace:** loss is capped at 1% of body weight per week (Helms 2014, PMID 24864135). Gain is capped at 0.5 / 0.375 / 0.25% per week for beginner / intermediate / advanced (Iraki 2019, PMID 31247944). 1 kg ≈ 7,700 kcal.
- **Floor:** never below 1,500 kcal (men) or 1,200 kcal (women). If your date needs a faster pace, the app warns you and suggests the earliest safe date.
- **Protein:** 2.2 g/kg of goal weight when cutting, 2.0 g/kg for recomp, 1.8 g/kg when gaining, 1.6 g/kg at maintenance (Morton 2018, PMID 28698222; ISSN 2017, PMID 28642676). Capped at 40% of calories.
- **Fat:** about 27% of calories, at least 0.5 g/kg. **Carbs** fill the rest (at least about 50 g when possible).
