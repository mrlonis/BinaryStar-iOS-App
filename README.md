<div align="center">

<img src="BinaryStar/Assets.xcassets/LockScreen.imageset/LockScreen.jpg" alt="The Binary Star galaxy" width="128">

# Binary Star

A calm, simple binaural beats app for iPhone and iPad.

</div>

Binary Star plays one tone in your left ear and a slightly different one in your right. With 200 Hz on the left and 206 Hz on the right, you hear a soft pulse 6 times a second that isn't in either tone. That pulse is the binaural beat. It needs headphones, so that each ear hears only its own tone.

I use it for meditation. It isn't on the App Store yet.

<p align="center">
  <img src="https://github.com/user-attachments/assets/2130c836-0dec-4ace-9f20-f3b74567105e" alt="The main screen: a 6 Hz beat, the waves, a frequency for each ear, tone and noise volume, and a 20-minute timer" width="300">
  &nbsp;&nbsp;
  <img src="https://github.com/user-attachments/assets/06725e9f-3724-48c8-9b04-4a1ac386e1ad" alt="The Timer sheet: length, ease-in, bells, and the Sleep and Wake endings" width="300">
</p>

## What it does

- **Tones:** set each ear anywhere from 40 to 1,000 Hz with a slider, half-hertz buttons, or by typing. The waves show each ear and the beat they make together.
- **Layers:** play up to three pairs of tones at once. If two tones in the same ear are close enough to clash, the app says so and can move one to a clear spot.
- **Background sound:** white, pink, or brown noise, ocean swells, or ocean surf, with its own volume.
- **Timer:** from 5 minutes to 8 hours, or play until you pause.
  - **Ease in** starts at 12 Hz and slides down to the beat you chose, if yours is slower.
  - **Sleep** fades to silence over the last 2 minutes.
  - **Wake** speeds a slower beat up to 16 Hz over the last 3 minutes, then fades out.
  - **Bells** can mark the start and the end: a singing bowl, a temple bell, or a chime.
- **Favorites:** save a sound under a name and return to it with a tap.
- **Siri and Shortcuts:** start or stop without opening the app.
- **Apple Health:** save your listening as Mindful Minutes, if you turn it on.

It keeps playing with the screen locked, and pauses if your headphones disconnect.

### Siri

| Say | What happens |
| --- | --- |
| "Start Binary Star" | The same as pressing Play |
| "Start *[favorite]* in Binary Star" | Plays that favorite |
| "Start 20 minutes in Binary Star" | Plays the current sound with a 20-minute timer |
| "Stop Binary Star" | Fades out and ends the session |

To choose a favorite and a length together, make a shortcut in the Shortcuts app.

## About the labels

The app shows the usual brainwave name for each beat, such as "Theta · Deep meditation" for 6 Hz. These are names for frequency ranges. They don't promise that listening will put you in that state, and Binary Star isn't a medical app.

## Privacy

There are no accounts, ads, or analytics, and the app has no networking code. Settings and favorites are stored on your device. Saving to Apple Health is off until you turn it on, and the app only writes Mindful Minutes. It never reads your Health data.

The [privacy policy](https://mrlonis.github.io/BinaryStar-iOS-App/privacy.html) has the details.

## Accessibility

Binary Star supports VoiceOver and Dynamic Type, and the waves stay still when Reduce Motion is on. Nothing on screen flashes or pulses at the beat rate, because that could trigger seizures.

## Build it

You need a Mac with Xcode 27 or later, and an iPhone, iPad, or simulator with iOS 18 or iPadOS 18 or later. There are no packages to install.

1. Clone the repo and open `BinaryStar.xcodeproj`.
2. Choose the **BinaryStar** scheme and a simulator, then press Run.

To run it on your own iPhone or iPad, open **Signing & Capabilities** for the BinaryStar target, choose your team, and change the bundle identifier to one of your own.

To run the tests, use the commands in [CLAUDE.md](CLAUDE.md). Some tests play real audio or drive the screen, so they can't all run at the same time.

## How it's made

It's written in Swift 6 and SwiftUI, using only Apple's frameworks. Every sound is generated in code as it plays, so there are no audio files.

| Folder | What's in it |
| --- | --- |
| `BinaryStar/Audio` | The tones, noise, ocean, and bells, and the audio engine |
| `BinaryStar/Model` | Settings, favorites, and the rules for beats and sessions |
| `BinaryStar/Views` | The screens and controls |
| `BinaryStar/Intents` | Siri and Shortcuts |
| `BinaryStarTests`, `BinaryStarUITests` | Tests, including ones that measure the generated sound |

A few rules shape the audio code:

- **The left and right tones never mix.** The beat only exists because each ear hears its own tone.
- **Every change glides.** Jumping straight to a new frequency or volume makes a click.
- **The audio thread never waits.** It has to deliver sound on time, so the code there doesn't lock, allocate memory, or log.

I build it with [Claude Code](https://claude.com/claude-code). [CLAUDE.md](CLAUDE.md) holds the working rules and a map from each feature to its files and tests.

## Contributing

Bug reports, ideas, and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to help, and what you agree to when you send code.

## Using the code

The code is public so that other people can learn from it. You're welcome to read it, take ideas from it, and build, change, and run it on your own devices. You can also fork it on GitHub to work on a contribution.

Apart from that, please don't publish the code or an app made from it, on the App Store or anywhere else, even if you've changed it. The name, icon, and artwork aren't for reuse either. If you'd like to use some of the code in a project of your own, [ask me first](mailto:mrlonis.apps@gmail.com).

Copyright © 2026 Matthew Lonis.
