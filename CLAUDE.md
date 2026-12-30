# Binary Star

A SwiftUI binaural beats app for iPhone and iPad, iOS 18 and iPadOS 18 and later. No packages. Folders are synced with the targets, so new files need no project edit.

## Which files to open

Open only the rows a change needs. Search with `grep` for an existing helper before writing one. Don't read all the tests: open the matching file, and in `BinaryStarUITests.swift` (over 2,000 lines) find the `// MARK:` section and read only that.

| Change | App files, in `BinaryStar/` | Tests, in `BinaryStarTests/` |
|---|---|---|
| Tones, fades, timer in samples | `Audio/BinauralGenerator` | `BinauralGeneratorTests`, `OnePairRecordingTests` |
| Tone volume | `Audio/BinauralGenerator`, `Model/Settings`, `Views/ToneSlider` | `ToneVolumeTests` |
| Noise sounds and switching | `Audio/*Noise`, `Audio/NoiseMix`, `Model/NoiseType` | `NoiseTypeTests`, `NoiseSwitchTests`, `OceanWaveTests` |
| Extra pairs (Layers), clashes | `Model/ExtraPair`, `Audio/PairMix`, `Views/Layers*` | `ExtraPairTests`, `PairTests`, `LayersButtonTests` |
| The two tones, their text and limits | `Model/TonePair` | `EaseInTests`, `ExtraPairTests` |
| Sleep, Wake | `Model/SessionEnding`, `Audio/SCurve` | `SessionEndingTests` |
| Ease-in | `Model/EaseIn`, `Audio/SCurve` | `EaseInTests`, `EaseInAudioTests` |
| What a session will do, in words | `Model/SessionText` | `SessionTextTests` |
| Start and end bells | `Audio/Bell`, `Audio/BinauralGenerator`, `Model/BellSound`, `Player`, `Views/TimerSheet` | `BellTests`, `PlayerTests` |
| App to audio thread | `Audio/ToneControls`, `Audio/ToneRenderer` | `NoiseSwitchTests`, `PairTests`, `AudioEngineTests` |
| Engine, session, headphones | `Audio/AudioEngineHost`, `Audio/AudioSessionEvents`, `Model/OutputHint` | `AudioEngineTests` |
| Playback state, lock screen | `Player`, `NowPlaying` | `PlayerTests` |
| Siri and Shortcuts: actions, phrases, what can be named | `Intents/*`, `Player`, `BinaryStarApp` | `IntentTests`, `PlayerTests` |
| Alert when audio can't start | `Player`, `Views/AudioAlert`, `ContentView` | `AudioAlertTests` |
| Mindful Minutes, Health switch | `HealthStore`, `BackgroundTask`, `Player`, `Views/SaveToHealthSwitch` | `MindfulMinutesTests`, `PlayerTests`, `TimerSheetTests` |
| Age check: when it asks, Apple's sheet | `AgeCheck`, `SystemAgeRange`, `ContentView` | `AgeCheckTests` |
| Saved settings, limits | `Model/Settings`, `Model/Frequency` | `ModelTests` |
| Favorites | `Favorites`, `Model/Favorite`, `Views/Favorites*` | `FavoriteTests`, `LayeredFavoriteTests` |
| Beat text | `Model/Beat`, `Model/Beats`, `Views/BeatReadout` | `BeatsTests`, `ModelTests` |
| Main screen layouts, which sheet is open | `Views/ScreenLayout`, `ContentView`, `Views/GrowingStack` | `ScreenLayoutTests`, `GrowingStackTests`, and `// MARK: - iPad` in the UI tests |
| Space for the window buttons that iPadOS draws at the top left | `Views/WindowControls`, `ContentView` | `WindowControlsTests` |
| Waves | `Model/WaveTraces`, `Views/WaveDisplay` | `WaveTracesTests`, `WaveDisplayTests` |
| Timer row | `Views/TimerControl` | `TimerSheetTests` |
| Timer sheet, lengths | `Views/TimerSheet`, `Views/ChoiceGrid`, `Model/Settings` | `TimerSheetTests`, `TimerLengthTests` |
| Public support page and privacy policy, on GitHub Pages | None. They're in the `docs` folder | |
| Email Support: its text, link, row and alert | `Model/SupportEmail`, `Views/EmailSupportButton`, `Views/SettingsSheet` | `SupportEmailTests` |
| Settings page, gear | `Views/SettingsSheet`, `ContentView` | `TimerSheetTests` |
| Shared by views: stacking rows, 44-point taps, percentages | `Views/RowLayout`, `Views/TapTarget`, `Model/Percentage` | |
| Noise and ear controls | `Views/NoiseSlider`, `Views/FrequencySelector` | `NoiseSliderTests` |

`SignalAnalysis.swift` has the shared audio test helpers: `Recorder`, `NoiseRecorder`, and frequency and level measurements.

## Build and test

Run from the repo's root. Build once, then test that build on any phone. Build again after any Swift change.

```bash
xcodebuild build-for-testing -quiet -scheme BinaryStar -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/BinaryStar ARCHS=arm64
```

Test one or more suites, by struct name and not file name:

```bash
xcodebuild test-without-building -scheme BinaryStar -derivedDataPath /tmp/BinaryStar -parallel-testing-enabled NO -collect-test-diagnostics never -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation),OS=18.0' -only-testing:BinaryStarTests/BeatsTests > /tmp/BinaryStar/test.log 2>&1; echo "exit $?"; grep -E 'Test run with|recorded an issue|error:|\*\* TEST' /tmp/BinaryStar/test.log | tail -30
```

- The table lists test files, and many hold several suites with other names. Get the names with `grep '^struct' BinaryStarTests/<File>.swift`. For example, the `NoiseTypeTests` suite is in `ModelTests.swift`, while `NoiseTypeTests.swift` holds `NoiseSourceTests` and `NoiseLevelTests`. Check that the number of tests that ran makes sense.
- `-collect-test-diagnostics never` matters: without it, one failed test keeps `xcodebuild` busy for minutes after the tests are over.
- One UI test: `-only-testing:'BinaryStarUITests/BinaryStarUITests/resetIsEasyToTap()'`. Keep the parentheses, and argument labels as in `name(minutes:)`. Without them nothing runs and it still says it succeeded, so look for `Test run with` and the count.
- The four phones: `iPhone SE (3rd generation)` and `iPhone 13 mini` with `OS=18.0`, `iPhone 17e` and `iPhone 18 Pro` with `OS=27.3`.
- The two iPads: `iPad Air 11-inch (M4)` with `OS=27.3`, and `iPad mini (6th generation)` with `OS=18.0`. The app's window must be full screen on them, and iPadOS remembers its size, so make it full screen again after trying a smaller one.
- Full run: repeat `-destination` for each phone, and use a separate log for each command.
  - UI: `-only-testing:BinaryStarUITests` on all four phones at once, in one launch, with parallel testing off. Then the same on the iPad Air.
  - UI on the iPad mini: only the tests under `// MARK: - iPad`.
  - Unit: `-only-testing:BinaryStarTests -skip-testing:BinaryStarTests/PlayerTests -parallel-testing-enabled YES`, two devices at a time, on the four phones and the iPad Air. Four overload the Mac.
  - Then `-only-testing:BinaryStarTests/PlayerTests` by itself, with parallel testing off, because it plays real audio.

## Checking routine

Follow this unless the prompt asks for something else.

- While working, run only the affected tests, on the iPhone SE (3rd generation) with iOS 18. If the main screen or a sheet changed, also on the iPad Air.
- Before the pull request, run everything once on all four phones and the iPad Air, and the iPad section on the iPad mini. If something fails, rerun only that while fixing it. If the fix changes app code, finish with one more full run.
- Don't rerun tests when nothing changed.
- Compare audio with `main` only when the audio code changed.
- Outside the test suite, check accessibility and large text only on screens that changed.
- Break the code on purpose only to test new audio tests, three times at most.
- Take only the screenshots the prompt asks for.
- Upload pull request images with `gh pr create --attach 'shot.png#Alt text'`, not the browser. To place one, write `![Alt text](./shot.png)` in the body file.

## Simulator and XCTest quirks

- Launching within 0.2 seconds of the last UI test's end makes XCTest report a false crash, and then taps and lookups fail. The 1-second wait in the UI suite's `init` prevents it, so keep it, and add it to any new UI suite.
- If the app "is not running" in a UI test, read `~/Library/Logs/DiagnosticReports` first. Many element lookups per scroll step crash XCTest on iOS 18, so search one `app.snapshot()` instead.
- `app.buttons["…"]` throws for names over 128 characters. Match `label` with an `NSPredicate`.
- The accessibility audit's text-size check reports rows that larger text pushes off the screen.
- On iOS 18, the audit also misreads a list row that the edge of the screen cuts in two, and reports it without an element.
- An alert shown from behind a sheet, or while a sheet is closing, is lost. `audioAlert` shows how to avoid that.
- iOS moves a switch as soon as it's tapped. If the setting then doesn't change, SwiftUI won't move it back. See `SaveToHealthSection`.
- A `List` doesn't animate a change in a row's height. Give content that comes and goes its own row. UI tests don't notice, so check with `simctl io recordVideo`.

## Rules

- Code that runs on the audio thread (`BinauralGenerator.render` and all it calls) must not lock, allocate, log, wait, or call Objective-C. Avoid arrays and stored statics there, and use separate properties and computed statics.
- The main screen's layout is chosen from the window's size and the text size, never from the kind of device. All layouts share one scroll view with the controls in it, because the alert for typing a frequency closes if its row becomes a different view.
- iPhone is portrait only. iPad rotates and resizes, and neither may interrupt the sound, reset the timer, or close a sheet or alert.
- The app has one window. `UIApplicationSupportsMultipleScenes` stays `false`, because the player is shared.
- The app defaults to the main actor. Audio and model types must be `nonisolated`, or the render closure crashes.
- Settings reach the audio thread only through the atomics in `ToneControls`. Values that must change together share one atomic.
- Every audible change is smoothed, with no clicks or jumps, even when changed again partway through a fade.
- One pair of tones must sound exactly as before. Don't re-record `OnePairRecordingTests` to make it pass.
- The app hasn't been released, so stored data may change freely until it is, with nothing to migrate. Missing or bad stored values must still never crash it: settings fall back to a default, and a favorite with one is skipped.
- Tests can't tell how something sounds or behaves on a real iPhone or iPad. Say so in the pull request, with what to listen for.
- The left and right tones never mix.
- Nothing on screen flashes or pulses at the beat rate, because it could trigger seizures.
- No text claims that the app improves health or causes a mental state. The brainwave labels in `Model/Beat`, such as "Theta · Deep meditation", are the one exception: they name the ranges and aren't promises, so keep them as they are.
- The app only writes Mindful Minutes to Apple Health, and never reads or asks to read Health data. Info.plist still needs NSHealthShareUsageDescription, because Apple refuses uploads without it. Tests use `FakeHealth`, never the real store or its permission sheet.
- The app requests an age range only where a law requires it, and never uses, stores, or logs the answer. Tests use `FakeAgeRange`, never Apple's service or its sheet.
- The support email never includes names, identifiers, favorites, or anything about Apple Health, and the app never sends it by itself.
- If the app starts to store, send, or read anything new, update `docs/privacy.html` in the same pull request, and tell me to check the privacy answers in App Store Connect.
- A phrase for Siri can hold only one parameter, and must include the app's name as `\(.applicationName)`.
- The app is always dark, and supports VoiceOver, Dynamic Type, and Reduce Motion.
- All sound is generated in code, with no audio files, and only Apple frameworks are used.
- Work on a branch and open a pull request. Never push to `main`.
