import SwiftUI
#if canImport(MusicCore)
import MusicCore
#endif

struct Lesson: Identifiable {
    let id:Int
    let code,title,why,tryIt,goal:String
    init(_ id:Int,_ code:String,_ title:String,_ why:String,_ play:String,_ goal:String) {
        self.id=id; self.code=code; self.title=title; self.why=why; tryIt=play; self.goal=goal
    }
    static let stages = ["Guitar & harmony","Time & phrasing","Chord tones","Learn a standard","Jazz vocabulary","Live improvisation"]
    static let all:[Lesson] = [
        .init(0,"1.1","Find your way around the neck",
              "The thickest string is 6, low E. String 5 starts on A. Each fret raises the pitch by one half step. B to C and E to F take one fret. The other natural notes take two.",
              "Name the natural notes up both strings. Fill the gaps with sharps or flats until you can find all 12. For an octave, move two strings toward the floor. Add two frets for 6 → 4 or 5 → 3, three for 4 → 2 or 3 → 1. In the check, pluck the requested note once and mute it.",
              "Find 10 in a row within 2.5 seconds each and ±15 cents. Match the octave. Check the string yourself since two strings can produce the same pitch."),
        .init(1,"1.2","Hear the shape of a chord",
              "A shell is the smallest useful outline of a chord. The root names it, the third tells you major or minor, and the seventh separates major 7 from dominant 7.",
              "Start on string 6, then switch to 5. Play root, third and seventh together for maj7, m7 and 7. Include the flat fifth for m7♭5 and dim7. A diminished seventh sits one fret below a minor seventh.",
              "Aim for a single attack within 40 ms and sustain all required notes together for a beat. Wes checks the sustained pitches. Listen back to your attack with your teacher."),
        .init(2,"1.3","One octave, two positions",
              "Start on string 6 or 5. Climb a major scale by moving 2, 2, 1, 2, 2, 2 and 1 frets in pitch. Use adjacent strings so your hand stays in one area.",
              "Say 1 through 8 going up and back down. Pause to sing 3, 5 and 7 against the root, then find them on the neck. For the check, play quarter notes and touch the top only once.",
              "At 70 BPM, play all 15 pitches correctly, each within 50 ms of its beat."),
        .init(3,"2.1","Put the swing in the offbeat",
              "Straight eighths split a beat in half. Try counting ONE-trip-LET and pick only the first and last syllables. Let the second note lean toward the next beat.",
              "Use a single pitch. After the count-in the click lands on 2 and 4. Play eight notes per bar. Try four bars straight, then four swung and compare.",
              "Play four continuous bars at 100–120 BPM. Aim for a long-to-short split between 60:40 and 67:33. This is a practice target. Swing varies with the band and tempo."),
        .init(4,"2.2","Finish a phrase and leave space",
              "For staccato, relax the fretting hand just after picking. For legato, keep a note ringing until the next one starts. Contrast a ghosted note with a slide or hammer-on.",
              "Play two bars, then damp all six strings for two bars. Keep counting silently. Repeat with a different articulation.",
              "Keep the input below the noise gate for at least 75% of the two rest bars. Use headphones so the backing stays out of your mic."),
        .init(5,"3.1","Turn a chord into a line",
              "An arpeggio sounds the notes of a chord one at a time. Build a major seventh from 1, 3, 5, 7. Lower the seventh for dominant, also lower the third for minor and then lower the fifth for half-diminished.",
              "Play root, third, fifth and seventh up and down over one chord. Keep your hand in one position. Say the note names, then switch quality.",
              "Play through four bars at 80 BPM. Include all four tones, stay inside the chord on every note and play in every bar."),
        .init(6,"3.2","Connect the thirds and sevenths",
              "A ii–V–I is a path home. In C it goes Dm7, G7, Cmaj7. Try C → B → B, the seventh of ii, third of V and seventh of I. Another line is F → F → E.",
              "Play a third or seventh on beat 1 of each bar, including the second bar of I. Hold each note, then release it before the next downbeat. Prefer common tones and steps of one or two frets.",
              "Hit each downbeat within 80 ms. Complete three consecutive four-bar cycles in each of three keys."),
        .init(7,"4.1","Sing the head and follow the form",
              "The head is the tune you sing. A chorus is a complete trip through the form. In this ABAC study each letter lasts eight bars. The first A returns at bar 17. C gives it a different ending.",
              "Listen to the model. Sing a phrase, find it in one position and repeat it without looking. Try this process with your own score of But Not for Me. For the check, play the whole Wes study over the band.",
              "Play the 32-bar head with at least 85% correct pitches and 80% of attacks within 100 ms of their written time."),
        .init(8,"4.2","Comp through a chorus",
              "Comping means accompanying a soloist. Keep your chords short enough to leave the soloist room. Choose shells with the least movement between thirds and sevenths.",
              "Play four light quarter notes per bar or a Charleston on beat 1 and the swung ‘and’ of 2. Keep your eyes one bar ahead, especially at bars 9, 17 and 25.",
              "Stay with all 32 bar changes. Sound a chord in every bar and match the required chord tones in at least 90% of bars."),
        .init(9,"4.3","Improvise inside the changes",
              "A solo can start with just two notes. Pick a rhythm you can sing, then move its pitches to fit the next chord.",
              "Choose from the root, third, fifth and seventh of each chord. Try answering your first idea two bars later. Plan any full-bar rests before you begin.",
              "Across the 32-bar chorus, land at least 90% of notes inside the current chord. Include a note in every bar except planned rests."),
        .init(10,"5.1","Approach a target by half step",
              "In C, D Dorian over ii, G Mixolydian over V and C Ionian over I use the same notes with different centers. A chromatic approach steps outside that scale and resolves by one fret.",
              "Put chord tones on beats 1 and 3. Use scale tones on 2, 4 or the offbeats. Try D♯ just before E on Cmaj7. Resolve each outside note straight to a chord tone.",
              "Make four clean chromatic resolutions in eight bars of ii–V–I. Keep strong beats inside the chord and resolve each outside note."),
        .init(11,"5.2","Surround a note, then move the line",
              "An enclosure circles a target before landing on it. Aim at E by playing F, D♯, E. Use a scale step above and a chromatic step below, then try two half steps.",
              "Listen to each of the three lines. Sing the contour, play it and move the same distances in a new key. Follow the cycle of fourths from C to F to B♭ to E♭.",
              "At 100 BPM, play the same line in four keys with at least 90% accuracy in pitch contour and timing."),
        .init(12,"5.3","Answer by ear",
              "Listen for the direction and rhythm before reaching for a fret. Quietly sing the last note to give yourself an anchor.",
              "Listen through the first two bars. Echo the call during the next two over the same chord. The notes stay hidden. Retry the same call before asking for a new one.",
              "Within three attempts, match the exact pitches and place every attack within 100 ms."),
        .init(13,"6.1","Shape two choruses",
              "Think of a solo as a conversation. Start quietly with space between short phrases. In the second chorus, increase energy without speeding up.",
              "Play two four-bar choruses. Add more notes and a little more volume in the second. Land on chord tones on beat 1, then finish clearly so the next player can enter.",
              "Average at least 1.5 times as many notes per bar in chorus two. Avoid clashes on beat 1 of every chord change. Compare the two volume readings."),
        .init(14,"6.2","Read your session report",
              "Harmonic accuracy tracks chord tones on strong beats. Swing shows how far the offbeat sits into each beat and the distance from the target. Space is the percentage of time below the noise gate. Key coverage counts passed keys out of twelve for each drill.",
              "Look for one thing to change. If swing is uneven, repeat a single note on the 2 and 4 click. If every bar is full, try two bars of silence. Keep a short reflection in Notes.",
              "Compare two takes of the same drill at the same tempo. A dash means there was too little information to score that measure.")
    ]
    var stage:Int { Int(code.prefix(1))! - 1 }
}
struct SyllabusPage:View {
    var body:some View {
        VStack(alignment:.leading,spacing:19) {
            Overline("Jazz lock-in   /   Reading edition")
            Text("Guitar syllabus").font(.display(39))
            Text("Work at a comfortable speed first. Use the targets below when you can play the exercise without stopping.").font(.display(18)).foregroundStyle(Palette.muted)
            ForEach(0..<6,id:\.self) { stage in
                Rule().padding(.top,14)
                Text("\(stage+1)    "+Lesson.stages[stage]).font(.display(27)).foregroundStyle(Palette.gold)
                ForEach(Lesson.all.filter { $0.stage == stage }) { item in
                    VStack(alignment:.leading,spacing:10) {
                        Text(item.code+"   "+item.title).font(.system(size:18,weight:.semibold))
                        Text(item.why+"\n\n"+item.tryIt).font(.display(17)).lineSpacing(5)
                        Text(item.goal).font(.italicDisplay(16)).foregroundStyle(Palette.muted).lineSpacing(4)
                    }.fixedSize(horizontal:false,vertical:true).padding(.vertical,6)
                }
            }
        }.frame(maxWidth:710,alignment:.leading).textSelection(.enabled)
    }
}
