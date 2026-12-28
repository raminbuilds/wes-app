<img width="200" alt="Wes Logo" src="Resources/WesLogo.png" />

# Wes · Guitar practice for Mac

Wes is a native macOS practice app for guitarists, with tools for ear training, jazz study, rehearsal, and capturing musical ideas.

[Download Wes for Mac](https://raminbuilds.github.io/wes/) ·
[Website and release instructions](https://github.com/raminbuilds/wes) ·
[Build from source](#project)

## 🎸 Practice tools

- **Tuner** with note and cents feedback.
- **Ear trainer** with interval and fretboard exercises using guitar input.
- **Chord tools** for learning shapes and identifying chords and possible inversions.
- **Jazz studies** covering voicings, comping, improvisation, and fretboard navigation.
- **Rehearsal tools** with adjustable accompaniment, instruments, tempo, and transposition.
- **Metronome** with time signatures, click sounds, and beat accents.
- **Notes** with formatting, folders, tags, attachments, screenshots, and guitar recordings.

Wes includes original practice studies. Other charts and melodies depend on material imported into your local library. Pitch, chord, and timing feedback are estimates and depend on the input signal and setup.

## ⬇️ Install and set up

1. Download Wes from the [website](https://raminbuilds.github.io/wes/).
2. Open the ZIP and drag `Wes.app` into **Applications**.
3. Open Wes and allow microphone access when using guitar input.
4. Open **Audio setup**, select your interface and choose the input channel connected to your guitar.

If your active interface disconnects, Wes waits for the same device and channel when it can identify them. Recording stops on disconnect. Check the meters before starting another take. Use **Audio setup → Cancel reconnect** to switch inputs.

When updating, quit Wes first and choose **Replace** when copying the new app into Applications. For the latest system requirements, see the download page.

> [!NOTE]
> Current builds are locally signed and have not been notarized by Apple. macOS may require approval in **System Settings → Privacy & Security** before opening Wes. Only approve a download if you trust its source.

## 🎵 Practice and rehearsal

Set A4 in **Audio setup**, then tune your guitar. **Ear trainer → Fretboard** lets you adjust the pitch tolerance, hear an interval and play both notes. Scoring pauses during examples. Fretboard completions count toward the current session. The other listening exercises share a saved score.

In **Jazz Lock-in → Listening settings**, measure the quiet level with muted strings. Use headphones for the timing check, count four clicks, then play one short note per click. The suggested offset includes your own timing. Apply it only if it helps. The feedback page compares recent takes with matching settings.

In **Standards**, select a chart and adjust the ensemble, tempo, feel, and transposition. Use the mixer to mute or solo instruments. Choose **Standard drums** to change the kit while playing. **Follow feel** restores automatic kit selection. For straight timing, choose **Straight** in the Feel menu. Melody playback depends on whether a chart has a reference melody attached. You can import a suitable single-note MIDI file for a chart.

The metronome runs independently of the band and scored exercises. Stop it before starting their count-ins.

For the clearest guitar input, use a clean signal, select the correct interface channel, and use headphones to reduce sound leaking into the microphone. Use TONE3000 separately for amp monitoring.

## 🎼 Import a chord chart

Open **Standards → Library → Import library…**. Choose a JSON file containing one chart or an array of charts. A simple two-bar practice example follows.

```json
{
  "title": "Two-bar practice",
  "bars": 2,
  "events": [
    {"b": 0, "r": 2, "q": "m7"},
    {"b": 4, "r": 7, "q": "7", "s": 11}
  ]
}
```

- `b` counts beats from zero, with four beats per bar. List events in strictly increasing order within the chart.
- `r` is the root and optional `s` is the bass. Both use pitch classes from C = 0 through B = 11.
- `q` must match a suffix in [ChordFormula.all](Sources/MusicCore/ChordAnalysis.swift), including any flat or sharp symbols. Use an empty string for a major triad.

An imported chart takes precedence over an existing title, ignoring case. Keep a backup before replacing a library. For the melody, select a single-note track in the MIDI importer. Split overlapping parts into separate tracks first.

## 📝 Notes and local data

Create notes for practice ideas, add tags and folders, and insert files or screenshots. **Record idea** captures the selected guitar input directly into a note. Click the small gold play dot to listen, pause or scrub. Drag it to move the recording, or right-click to rename or export it.

**Notes → Storage** lists removed attachments that are still on disk. Review the list before moving anything to the Trash. Cleanup clears Undo in the current note.

Wes keeps the library, melodies, notes and attachments in this folder.

```text
~/Library/Application Support/Wes
```

Notes are stored locally and are not synced or encrypted by the app. Back up the Wes folder before moving to another Mac or making major library changes.

<a id="project"></a>
## 🛠️ Project

You need a Mac with Xcode and its command line tools to build Wes.

Open `Wes.xcodeproj` in Xcode and run the **Wes** scheme on **My Mac**. You can also use the integrated terminal in VS Code from the repository root.

Use **Product → Test** in Xcode or run `swift test --build-system native -c release` for the core tests. To also check sampler playback, MIDI import, input selection and a temporary notebook, run the full local suite.

```sh
bash Tools/TestAll.sh
```

These checks use offline rendering and synthetic recordings. Test actual audio input separately with your guitar and interface.

Build an app for your Mac with the following command.

```sh
bash BuildApp.sh
```

For one app that runs on both Apple silicon and Intel, use the universal build.

```sh
UNIVERSAL=1 bash BuildApp.sh
lipo -archs dist/Wes.app/Contents/MacOS/Wes
```

The app is written to `dist/Wes.app`. For a universal build, check that `lipo` reports both `arm64` and `x86_64`.

The build script signs the app locally. Distribution signing and Apple notarization require additional setup. The [website repository](https://github.com/raminbuilds/wes#publish-a-new-wes-version) explains how to publish a tested build.

### How the app works

- [Wes](Sources/Wes) contains the SwiftUI screens. Core Audio delivers the selected channel to pitch and chord analysis, the exercise coach and the optional idea recorder.
- [MusicCore](Sources/MusicCore) handles music theory, detection, accompaniment and scoring. [Tests](Tests/MusicCoreTests) exercise it without a guitar.
- [WesSampler](Sources/WesSampler) renders scheduled notes and metronome clicks. The Standards player sends the result through AVAudioEngine.
- [Resources](Resources) holds the sound bank, icons, notices and app metadata. The build script and Xcode both bundle the project license.

<a id="chart-format-and-credits"></a>
## 📄 License and third-party credits

Wes application code is open source under the [MIT License](LICENSE). You may use, copy, modify, and distribute the covered software, including commercially, subject to the license terms. Keep the copyright and permission notices with copies or substantial portions of the software.

Third-party materials have their own terms. The Wes license does not replace them.

- **TinySoundFont**, by Bernhard Schelling and based on SFZero by Steve Folta, is included under its own MIT license. Preserve the [TinySoundFont license notice](Resources/TinySoundFont-LICENSE.txt).
- **GeneralUser GS**, by S. Christian Collins, provides the included sound bank. See the [GeneralUser GS license](Resources/GeneralUser-LICENSE.txt), including the author's note about sample origins.
- **ChoCo** was a source for chart metadata used by the earlier FretFoundry library. See [ChoCo](https://github.com/smashub/choco), its [research paper](https://doi.org/10.1038/s41597-023-02410-w), and [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Composition rights remain with their respective owners.
- **Imported music, charts, and melodies** may be subject to rights held by their creators. The Wes license does not grant rights to third-party music.
- **Wes branding and media**, including the logo and screenshots, should be checked for applicable rights before reuse.

> [!WARNING]
> Wes is provided “as is,” without warranties of any kind. See the [MIT License](LICENSE) for its full terms.
