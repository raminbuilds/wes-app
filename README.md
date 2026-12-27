<img width="200" alt="Wes Logo" src="https://github.com/user-attachments/assets/e27ecb95-4424-4ae2-b2b1-5a919d5a9d00" />

# Wes · Guitar practice for Mac

Wes is a native macOS practice app for guitarists, with tools for ear training, jazz study, rehearsal, and capturing musical ideas.

[Download Wes for Mac](https://raminbuilds.github.io/wes/) ·
[Website and release instructions](https://github.com/raminbuilds/wes) ·
[Build from source](#project)

## 🎸 What Wes brings to the table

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

When updating, quit Wes first and choose **Replace** when copying the new app into Applications. For the latest system requirements, see the download page.

> [!NOTE]
> Current builds are locally signed and have not been notarized by Apple. macOS may require approval in **System Settings → Privacy & Security** before opening Wes. Only approve a download if you trust its source.

## 🎵 Practice and rehearsal

Use the tuner before playing, then explore ear training, chord lessons, Wes Montgomery studies, or Jazz Lock-in from the sidebar.

In **Standards**, select a chart and adjust the ensemble, tempo, feel, and transposition. Use the mixer to mute or solo instruments. Melody playback depends on whether a chart has a reference melody attached. You can import a suitable single-note MIDI file for a chart.

The metronome runs independently of the band and scored exercises. Stop it before starting their count-ins.

For the clearest guitar input, use a clean signal, select the correct interface channel, and use headphones to reduce sound leaking into the microphone. Use TONE3000 separately for amp monitoring.

## 📝 Notes and local data

Create notes for practice ideas, add tags and folders, and insert files or screenshots. **Record idea** captures the selected guitar input directly into a note.

Wes stores its local library, melodies, notes, and attachments under:

```text
~/Library/Application Support/Wes
```

Notes are stored locally and are not synced or encrypted by the app. Back up the Wes folder before moving to another Mac or making major library changes.

<a id="project"></a>
## 🛠️ Project

You need a Mac with Xcode and its command line tools to build Wes.

Open `Wes.xcodeproj` in Xcode and run the **Wes** scheme on **My Mac**. You can also use the integrated terminal in VS Code from the repository root.

Run the tests:

```sh
swift test --build-system native -c release
```

Build an app for your Mac:

```sh
bash BuildApp.sh
```

To build one app for Apple silicon and Intel:

```sh
UNIVERSAL=1 bash BuildApp.sh
lipo -archs dist/Wes.app/Contents/MacOS/Wes
```

The app is written to `dist/Wes.app`. For a universal build, check that `lipo` reports both `arm64` and `x86_64`.

The build script signs the app locally. Distribution signing and Apple notarization require additional setup. The [website repository](https://github.com/raminbuilds/wes#publish-a-new-wes-version) explains how to publish a tested build.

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
