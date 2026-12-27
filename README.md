# Wes · Guitar practice for Mac

This repository contains the Swift source for Wes, a native macOS app for ear training, jazz guitar practice and rehearsal.

[Download Wes for Mac](https://raminbuilds.github.io/wes/) · [Website and release instructions](https://github.com/raminbuilds/wes) · [Build from source](#project)

Wes 5.2 runs on macOS 13 or later. The app is built for Apple silicon and Intel and signed locally. It has not been notarized by Apple. For distribution beyond local use, configure Developer ID signing and notarization.

## First launch

Quit Wes before updating. If you already have Wes 4 or 5, your existing library is used automatically. For a first migration from FretFoundry, keep FretFoundry 3 installed during the first launch of Wes. Unzip Wes, drag it to Applications and open it. Click Library or press Command-F to search by title. You can use the standards player without enabling microphone access.

Wes looks for the installed FretFoundry.app in Applications, the current user’s Applications folder and beside Wes. It reads the local chart library and saves a private copy in ~/Library/Application Support/Wes/Standards.json. Open Library to confirm the charts appeared. The previous app is left intact. The original bundle identifier is retained to preserve practice progress, device preferences and imported MIDI excerpts.

The new download includes four practice studies and the GeneralUser GS sound bank. The standards come from your existing local collection. If you are moving Macs or your app is in another folder, choose Library → Import library and select the old app or your Standards.json. An import merges valid entries by title with incoming entries taking priority. Back up your library before importing revised charts.

## Rehearsing a tune

- Press Space to play or pause. Stop returns to the first bar of the selected section. The metronome button toggles a four-beat count-in when starting at the beginning of that section. Repeat controls looping.
- Click a bar to jump. Right-click a bar to set the start of a loop, then right-click the last bar to set its end. Section → Full chart clears the selection. Use the crosshair to follow the current bar or scroll freely.
- Click the tempo number for a slider and tap tempo. The plus and minus buttons change tempo during playback. Use Feel for swing, bossa nova, ballad or straight eighths. Transpose moves the notes, symbols, guide and fretboard together.
- Each chart remembers tempo, transposition, feel and section. Section → Reset tune settings resets that chart. Star tunes for quick access, or use Recent.
- Click the small chord diagram to see movable shapes and chord tones across the neck. Gold marks the root. Read the frets from low E to high E. A cross means mute. Try Guide tones only to practice connecting changes.
- For guitar practice, start with the piano trio preset and fill in the guitar part yourself. For comping practice, try just the horn, bass and drums. Use the guitar trio preset to hear short, separated guitar chords.

## Ensemble

Click each instrument name to change its sampled sound. M mutes a player. S solos it, and multiple players can be soloed together. The circular controls enable or disable parts. Use the faders to change the balance and the slider icon beside Master to set room ambience. The mixer remembers your changes. The full band preset enables all five players.

The five roles have nineteen sounds in total. Grand, electric and bright piano are available alongside jazz or clean guitar, double bass, fretless or finger bass, trumpet, muted trumpet, tenor or alto sax, lead piano, lead guitar, flute, clarinet, and jazz, brush or room drums. The lead is independent of comping. Bossa nova includes a two-bar rhythm with shaker, agogô, cowbell and rim clicks. Ballad selects a brush kit with swirls and taps. The arrangements use a 4/4 practice pulse and generated accompaniment. Charts can include introductions or repeated choruses from the source library.

## Play the head

Open Standards → Melody or Add melody. The four original studies come with reference lines. Older charts contain harmony only and play accompaniment until you attach a melody. Choose MIDI reads pitched tracks by track and channel, ignoring drum channel 10. Choose a single-note track from a .mid or .midi file you have permission to use. Check the preview and number of notes inside the chart. If the file has a one-bar count-in, set the offset to −4 beats. Correct key differences in semitones before saving. Confirm the form and repeats match your chart. The player does not infer pickups, expand repeats or guess which voice in a chord is the melody.

Match files by title accepts multiple single-line MIDI files. Name each file after the chart, excluding the extension. Matching ignores case. Existing heads are preserved. Each chart's attached melody is stored in ~/Library/Application Support/Wes/Melodies. The original file stays intact. Mute melody leaves the backing parts alone. Tap the lead instrument name or choose Lead in the melody panel to change the sound. The mixer remembers its lead selection across songs. Transposition and looping include the melody.

## Metronome

Open Practice → Metronome with Command-0. Turn the dial clockwise to increase tempo or counterclockwise to slow down. One full turn changes tempo by 100 BPM. Use the plus and minus controls for single BPM changes, or tap the pulse on Tap tempo. Space starts and stops the click on this page. The sidebar play button works across pages.

Choose a time signature from Presets or select 1–16 beats and the note value. BPM counts sets the length of a tempo beat. In 6/8 the default is a dotted quarter, with three eighth-note clicks per pulse. Choose Eighth to count each click separately. Set the meter and grouping first, since these reset the accent pattern. Click each numbered pad to cycle through strong, silent, soft and regular, or try Patterns → Only 2 and 4 in 4/4. Silent beats still light up. The five synthesized sounds, volume, tempo and accents are saved locally.

This metronome runs independently of the band and scored exercises. Stop it before starting their own count-ins. Use headphones to avoid mic bleed when recording an idea.

## Notes

Press Command-9. Create a note, set a title and enter comma-separated tags. The folder menu moves the note into an existing group or creates a new one. Empty groups disappear. Select any text before changing the style, size, bold, italic or underline. With no selection these controls affect typing. Notes are saved locally as individual JSON files with rich text and a searchable plain-text copy in ~/Library/Application Support/Wes/Notes. They are not synced or encrypted by the app. Back up the Wes folder to transfer notebooks. Deleting a note moves its file and associated attachment folder to the Mac Trash.

### Attachments and recordings

Place the cursor in the body. Choose Attach, drag files in from Finder, or use Command-V to paste a screenshot or copied file. Wes copies files into Notes/Attachments under a directory for each note. Image previews use the original file at full resolution when opened. Double-click a file or image to open the saved copy. Drag any attachment to move it through the text. Right-click for Rename, Save a copy, Show in Finder and Remove from note. Removing an item from the text leaves its local file in the note folder for undo and recovery until the whole note is trashed. Include the Attachments directory in backups. Use Wes 5.1 or later to edit notes containing attachments.

Select a device and input channel using the label beside Record idea. With the cursor where the idea belongs, click Record idea. The red dot and elapsed time show when recording has started. Enter a name during the take and press Stop & save. Changing notes or stopping input also ends the take. Input that was already running stays on after a normal save. Click the gold play button to play or pause, click the waveform to seek and right-click to rename or export. Audio is a dry mono 24-bit WAV at the selected input rate. The recorder takes that physical channel directly, so it leaves out system playback and software amp effects.

## Guitar input and lessons

Use Command-1 through Command-9 to open the nine sidebar destinations. Command-comma opens Audio setup. On a Scarlett, connect the guitar to an instrument input, enable INST where available and set the gain. Start input, grant microphone permission and select the physical channel whose meter responds. Use headphones to keep reference tones out of a live microphone.

Tune against the chromatic display or select a string. Ear trainer → Fretboard supports named intervals or listening exercises with an optional visual guide. Play each note separately. Correct input advances automatically. Chord studio teaches open and barre shapes. Identify chord suggests names, inversions and alternatives from clean input. Voicings with shared notes or missing roots can have multiple valid names.

Wes Montgomery moves from singing a line to octaves, voicings, comping and tone. Mark practiced is a personal checklist. Jazz lock-in has six stages, 14 practice topics and a session report. Syllabus is the continuous reading edition.

Use headphones, a clean instrument signal and consistent picking. Set the noise gate above idle noise. Listen first or Play backing lets you work without grading. Check take uses a four-beat count-in for metered exercises. The 10-note sprint starts immediately. Stage 4 uses the original ABAC study, independent of the selected standard. The dashboard remembers the most recent take per topic and the keys passed locally. Swing shows the mean fraction and deviation from 64%. Strong beats are graded against the chord. A dash means too little usable data.

These are practice estimates. Pitch and timing depend on pickup level, device buffers, room bleed, latency and articulation. Set latency correction in Listening settings. Pick cleanly and damp between attacks. The input cannot distinguish two strings at the same pitch, confirm hand position or resolve the spread of individual strings in a 40 ms strum. The shell exercise checks simultaneous pitch classes held for a beat. Use your ears to check how closely the strings start.

Use TONE3000 standalone for amp monitoring. Wes analyzes guitar locally. Audio is saved only when you choose Record idea.

## Project

On a Mac with Xcode and its command line tools, open `Wes.xcodeproj` in Xcode and run the **Wes** scheme on **My Mac**. You can also open this repository in VS Code and run the following commands from the integrated terminal at the repository root.

Run the tests and build a locally signed app for your Mac with

```sh
swift test --build-system native -c release
bash BuildApp.sh
```

For a release supporting Apple silicon and Intel, run

```sh
UNIVERSAL=1 bash BuildApp.sh
lipo -archs dist/Wes.app/Contents/MacOS/Wes
```

Both build commands write to `dist/Wes.app`. Check that the universal executable contains both `arm64` and `x86_64` before packaging it. The website has [separate publishing instructions](https://github.com/raminbuilds/wes#publish-a-new-wes-version).

To verify the sampler and sequencer through offline rendering, run

    ./dist/Wes.app/Contents/MacOS/Wes --standards-check

Run the Notes smoke test from a logged-in Mac session with

    ./Tools/CheckNotes.sh

An optional hardware check runs for three seconds after microphone permission has been granted. It reports per-channel levels without saving audio.

    ./dist/Wes.app/Contents/MacOS/Wes --audio-check Scarlett

## Chart format and credits

Import a JSON object or array of objects. Each chart has a unique title, an integer bars value from 1 to 512 and an events array. Each event has b for the zero-based quarter-note offset, r for the root pitch class from 0 through 11 with C as 0, q for the chord quality, and an optional s for a slash bass pitch class. Use strictly ascending beat offsets. See ChordFormula.all in Sources/MusicCore/ChordAnalysis.swift for accepted symbols.

Wes uses [TinySoundFont](https://github.com/schellingb/TinySoundFont) by Bernhard Schelling, based on SFZero by Steve Folta. The MIT license is in Resources/TinySoundFont-LICENSE.txt.

[GeneralUser GS 2.0.3](https://schristiancollins.com/generaluser) is by S. Christian Collins. The included Resources/GeneralUser-LICENSE.txt covers its use and redistribution. The supplied Wes logo is included as provided, with a separate Mac icon compiled for Finder and the Dock.

FretFoundry 3’s local chart metadata was adapted from the Real Book collection in [ChoCo](https://github.com/smashub/choco), de Berardinis et al., [Scientific Data, 2023](https://doi.org/10.1038/s41597-023-02410-w), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Earlier processing normalized symbols and inversions, converted beat positions and filtered unsupported entries. Composition rights remain with their respective owners.
