# Shadow Studio

A personal English and French shadowing app that runs on this Mac. The Mac app, browser and engine need no account, API key, subscription, or cloud audio processing, and include no analytics. The iOS and Android apps offer an optional sign-in that only links a Pro purchase across devices; you never need an account to practise, and no audio, transcripts, takes or lessons are uploaded. The one optional exception is PDF import in the Mac app, which uses your own ElevenLabs account to read the text aloud.

## Open it

Double-click **Start Shadow Studio.command** in Finder. It opens the studio in your browser at **http://127.0.0.1:8765**. Keep its Terminal window open while practising. Press Control-C in that window to stop.

## Mac app

Double-click **Build Mac App.command** once to create **Shadow Studio.app** in this folder. It is a native SwiftUI app (no browser or web view): the same practice loop, library, import, phrase editing and feedback, with native playback and microphone recording. Behind the scenes it starts the local Python engine from this folder (transcription, YouTube import, scoring) and stops that engine when you quit. If the browser launcher already started a matching engine, the Mac app shares it; that Terminal engine keeps running until you stop it with Control-C. Scores and your **data/** folder are identical to the browser version. Microphone access is requested the first time you record. Drag the app to the Dock or Applications; keep this folder where it is (rebuild the app if you move it). Building needs macOS 13+ and the Xcode Command Line Tools (`xcode-select --install`). If macOS blocks the app on first launch, right-click it and choose Open. If it can't start, it shows why, and the engine log is at `~/Library/Logs/Shadow Studio.log`.

The local speech model and dependencies are already installed in this folder. Keep the whole **Shadow Studio** folder together. The app listens only on this Mac. For a phone on the same Wi-Fi (no USB), you can opt in with `SHADOW_LAN=1 "./Start Shadow Studio.command"`: the engine then also answers on your local network and prints the address to type into the phone app. Anyone on that Wi-Fi could reach your lessons and recordings while it runs, so only use it on a network you trust.

## Your practice loop

1. Choose **Add a voice**, paste a YouTube video link, or upload an audio/video file. Choose **English** or **French** to match the source. Keep imports under 30 minutes and 150 MB. In the Mac app, **Upload a file** also accepts a PDF with selectable English or French text. A voice you choose from up to eight matching voices in your ElevenLabs account reads the first 20,000 characters (about 20 minutes, ending at a sentence), and the phrases use the PDF's wording when ElevenLabs supplies timestamps. Preview samples are free and your selection is remembered for each language. For French, save a narrator such as Nicolas or Guillaume to **My Voices** in the [ElevenLabs Voice Library](https://elevenlabs.io/voice-library), then choose **French** in Shadow Studio. PDF import needs the ElevenLabs command-line tool, signed in with `elevenlabs auth login`, and uses your ElevenLabs credits. Scanned PDFs without selectable text and password-protected PDFs are not supported.
2. Wait for local transcription and automatic phrase splitting. Each sentence ending starts a new phrase, except for recognized abbreviations and initials. Longer sentences are divided into short practice chunks, usually 2–6 seconds and capped at about 8 seconds, with a short lead-in and tail where there is room. The splitter prefers a continuous quiet gap near the word boundary. At a sentence ending or when needed to keep a chunk short, it falls back to estimated word timing if there is no clear pause; those cuts may need **Edit phrase**. Music, overlapping voices and inaccurate word timestamps can still affect boundaries. The first import may take a little longer while the speech model loads. French audio and recorded takes use a separate multilingual Whisper model, downloaded on first use. The Mac Mouth Guide uses an English pronunciation dictionary and is available for English lessons.
3. Play a phrase. Adjust playback speed or turn on Loop.
4. Choose **Recall** to hide the text and practise from memory.
5. Choose **Shadow**, put on headphones, and record while the original plays. Recording stops at the end of the phrase. Other modes let you stop the recording yourself; takes are limited to 34 seconds.
6. Review feedback, replay your take, or listen to **Original → you**.
7. Use **Edit phrase** to correct transcription or adjust start and end times. A change starts a new phrase version with fresh progress. **Restore previous phrase version…** switches the last edited phrase back to its previous text, timing, and progress. The same command switches forward again. Saving another edit replaces that restore point for the active set.
8. Use **Re-split phrases** (↻ in the browser, the session menu on Mac and mobile) to transcribe the lesson audio again in its saved language. The new phrases start fresh at phrase one. **Restore previous phrase set…** switches between the retained sets, including their edits and practice progress, and opens phrase one. Each successful re-split replaces the previous set kept for restore. The browser shows restore controls beside the session details, and the native apps offer them in the session menu. The original audio and revision-specific recordings and feedback stay in the lesson. The guided sample keeps its own phrase split.

If an interruption stops recording, the practice screen keeps any usable audio it captured. Choose **Submit captured take** or **Discard draft** before switching phrases or views. If submission fails, return to the same engine and submit the draft again. Retrying the same take can resume an existing review or pick up a result already saved to its original phrase version. Discard removes the copy on this device. An earlier submission may still finish and appear in Take history. Keep the app or browser tab open until you resolve the draft. Closing, reloading, or force-quitting can lose an unsaved take.

Choose **Try the guided sample** to practise with a built-in Mac voice. Listen to a phrase, record it with your microphone, then choose **Your take** to replay it or **Original → you** to compare. If the sample is unavailable, restart the local engine on the Mac and reopen the client, or use the import action to add your own clip.

On Mac and in the browser, open **Take history** from the practice card to replay recordings for the session and review their saved feedback. Each take shows its date, recording speed and original phrase text and timing. Compare attempts from the same phrase version and speed. Older feedback still linked to a phrase appears as a **Legacy take**. Audio files without a saved phrase link remain on disk. Mobile shows the latest feedback for the current phrase version.

On Mac, Shadow Studio reopens the last session at its selected phrase and remembers the selected phrase for each session. From Home, Voice Training, Breathing or Theatre, choose **Continue** in the sidebar to return to the displayed session and phrase. If the saved phrase changed and can no longer be matched, the session opens at phrase one. **Re-split phrases** also starts the session at phrase one.

In the browser, Shadow Studio reopens the last session and remembers the selected phrase for each lesson in that browser. Use **Continue** in Your library to return to the displayed lesson and phrase. If a saved phrase cannot be matched, the session starts at phrase one. Re-splitting also starts at phrase one. If the last session has been deleted, choose a different session from Your library.

On Mac and mobile Home and in the browser library, search session titles and filter by language or phrase progress. Sort by newest added, recently practised, title, or the share of phrases practised. **Recently practised** uses the date of the latest linked take and puts sessions with no dated take last. **Reset** clears your search and filters and restores newest-first sorting.

On Mac Home and in the browser library, **Practice progress** shows how many current phrases have a successful take and lists up to five recently practised sessions. Recorded practice time adds the audio duration of saved takes with duration metadata, including repeat takes and takes for earlier phrase versions. It covers takes saved with this version, and the summary shows how many linked takes have a duration. Older linked takes can still contribute to recency if they have a date. Unlinked older recordings and Voice Training drills are outside the summary.

## Breathing (Mac app)

Choose **Breathing** in the sidebar. In **breathwork**, click a dot or chevron, press **←** or **→**, drag the illustration, or swipe horizontally with two fingers over it. The five guides are resonance breathing, box breathing, physiological sigh, alternate nostril and belly breathing. Choose **meditation** for a timer without a set breathing rhythm.

Open **ⓘ** for instructions. Before starting, use the sliders button to change the timing, rounds or starting side where available. You can skip both holds in box breathing. The speaker toggles optional sound cues, initially off. Timing, technique settings and sound preferences stay on this Mac. Breathing uses no microphone and saves no session history.

Press **Space** to start, pause or resume. A three-second countdown precedes the displayed duration. Opening instructions or switching apps pauses the timer. Press **Esc** or click stop to end a session. Leaving the tab ends it too. At completion, choose **replay** or click the checkmark to return. Reduce Motion keeps the illustration still while the written cues continue.

## Theatre (Mac app)

Choose **Theatre** in the sidebar, then select **English** or **French**. The gallery remembers your choice. The library includes 23 full plays, a recorded two-person excerpt for each play and one original café scene. Open a cover to see the excerpt pair and the leading speakers in each scene.

- **Shakespeare** — *As You Like It*, *Hamlet*, *Julius Caesar*, *Macbeth*, *The Merchant of Venice*, *A Midsummer Night’s Dream*, *Much Ado About Nothing*, *Romeo and Juliet*, *The Tempest* and *Twelfth Night*.
- **Other plays in English** — *The Cherry Orchard*, *Cyrano de Bergerac*, *A Doll’s House*, *An Ideal Husband*, *The Importance of Being Earnest*, *Lady Windermere’s Fan*, *Pygmalion*, *The School for Scandal*, *The Seagull* and *She Stoops to Conquer*.
- **French** — *Le Proverbe manqué* and *Un double aveu* by Gustave Nadaud, and all 22 scenes of Molière’s *La Comtesse d’Escarbagnas*.
- **Original comedy** — *Scenes of Café Life*. In **The Regular**, Sam and Jo talk about Jo’s dog and a café regular who does the crossword. Choose **View poster** in the scene to see Sam and Jo in full.

### Listening and resuming

With no roles selected, choose **Listen to whole play** to start at the beginning with the microphone off. Use **Go to act** to find an act, then listen through it or open one scene. An act without scene divisions appears as one scene. **Recorded excerpt** opens a shorter rehearsal.

The library has 328 recordings. The plays and excerpts use bundled LibriVox recordings. The original café scene uses prerecorded synthetic voices. You don’t need to install voices on your Mac. Playback skips 1,364 unspoken cues, including 85 cast lines. You can read them with the arrow keys. Unspoken cues do not open the microphone or count toward your turns in recorded scenes.

In scenes XX and XXI of *La Comtesse d’Escarbagnas*, some voices overlap. Cue boundaries there are approximate.

Paper figures enter and leave on a clear stage. The current speakers move with the recording. Turn on Reduce Motion in macOS to keep the figures still.

Narration and offstage calls appear to the side of the cast. The narrator figure depends on the recording’s reader credit. An open book appears when the credit is missing or has no matching figure.

*Hamlet* begins with five illustrated, recorded scenes (47:23, 410 cues including narration). **Listen through Act I** stops after Scene V. **Rich Gifts** is the separate Hamlet and Ophelia excerpt from Act III.

Each full play keeps its own bookmark. The bookmark remembers your roles and whether you were playing a scene, an act or the whole play. You can change or clear those roles before choosing **Resume** to return to the saved cue. Finishing a scene moves the bookmark to the next scene. Finishing the final scene clears it. Excerpts and the café scene leave bookmarks alone.

### Rehearsal controls

On a play’s page, open **Choose roles**, search for one or more characters, the narrator or a group, then select **Done**. Choose **Rehearse whole play**, rehearse an act, or open a scene and press **Play**. You can also choose roles on stage, including in an excerpt or the café scene. Changing roles on stage resets the current scene to its first cue. Choosing roles alone leaves the microphone off.

During playback, the cast stops before your line and the microphone opens automatically. Allow microphone access if macOS asks. When you see **Recording**, say your line. After the app detects speech and then about **1.1 seconds of quiet**, it closes the microphone and the cast continues. If you have consecutive lines, the microphone opens for a new take on each line. A shared line counts as one turn even if you play both speakers.

Your line starts grey. As you speak, matching words turn white. Skipped words stay grey, and highlights can change as macOS revises what it heard. Each take starts fresh. This works for automatic and manual takes.

For live highlighting, choose **Allow speech** on your line if shown, then allow **Speech Recognition** when macOS asks. If access was denied, enable Shadow Studio in **System Settings → Privacy & Security → Speech Recognition**. If the prompt pauses rehearsal, return to your line and press **Play** for an automatic turn or **R** for a manual take.

Theatre uses on-device recognition in the language of the script, regardless of your Mac’s display language. On supported Macs with macOS 26 or later, choose **Install English** or **Install French** if the speech model is missing. The download starts only when you choose it. If it fails, check your connection and free space, then choose **Retry install**. On older Macs, check for the script language in **System Settings → Keyboard → Dictation**. Try a new take after setup.

Your voice stays on this Mac and Theatre never saves the live transcript. You can still record, listen back and rehearse hands-free using sound levels alone. Highlighting guidance stays on your line even if the microphone times out.

If the app detects no speech for **10 seconds**, it pauses on that line. Press **Play** to retry or **Skip line** to move on. Each take lasts at most **34 seconds**, including the wait for speech. The app listens for changes in sound level from the start of the take. When available, on-device recognition can also confirm a quiet reply. Background noise can keep a turn open and a long pause can end it early.

- Press **Space** to play or pause, including during recording. Playing again on your line starts a fresh take. Choose **Continue** to move on if you already have a take.
- Use **←** and **→** to move between cues while paused. Press **M** to hear a recorded line, **R** to start or stop a manual take on your line and **L** to listen back. A new usable take replaces the previous one for that line. If the microphone sends only silence or you stop an automatic take before speech is detected, your previous take stays available.
- Use **⌥←** and **⌥→** to change scenes in a full play. Your roles carry over. If none have spoken lines in a recorded scene, you hear the full cast. Act and whole-play rehearsals advance between scenes automatically.
- To hear the full cast without recording, open the role picker, choose **Clear · Listen only**, then start playback.
- Press **Esc** to go back one screen. Leaving or switching scenes clears your takes. They stay on this Mac and are excluded from practice history, scores and backups.

### Sources and availability

Scripts, artwork and recordings are bundled for offline rehearsal. Open **Scene credits** with the information button for the cast, readers and sources. The scripts use the credited editions and translations, including their editorial ellipses.

If a recording is missing, incomplete or doesn’t match the script, the scene is marked **Text only**. Press **Space** to advance one cue at a time. Choose roles and use **R** and **L** to record and replay your own lines manually. Automatic recording is off in text-only scenes. Continuous playback is available for acts and plays with recordings for every scene. Other recorded scenes and excerpts can still be opened separately. Rebuild the app with the complete Theatre files to restore missing content.

*Scenes of Café Life* uses synthetic voices. The other recordings come from [LibriVox](https://librivox.org/), which releases its recordings into the public domain in the United States. Copyright rules may differ elsewhere. Check local rights before reusing or distributing the recordings outside the US.

## Voice Training (Mac app)

Choose **Voice Training** in the Mac sidebar to practise one voice skill before shadowing. This is a separate screen with horizontally scrollable tabs for **Pitch, Intonation, Stress, Rhythm, Pace, Pauses, Energy, Articulation, and Connected Speech**. Each tab starts with simple drills and moves toward short phrases. Every level follows **Hear → See → Try → Feedback → Try Again**; you can open any technique or level at any time.

Examples use synthesized tones for isolated pitch, energy, and rhythm patterns, and the ElevenLabs Bella voice (American English) for speech. Spoken examples are generated on first play through the Homebrew ElevenLabs CLI and saved in **data/voice-training-audio/**. First generation needs internet and uses your ElevenLabs credits; saved clips replay offline, including after restarting. The CLI uses your existing Keychain login (`elevenlabs auth login`); no key is embedded in the app. Pitch charts compare movement around your own comfortable range, rather than matching another voice’s natural pitch. Rhythm pulses follow the example or your recording timer. Pace drills ask you to hear the target first, then compare its time with your speech duration; leading and trailing silence is trimmed from your take. Pauses appear as phrase groups and timeline dividers. Energy guides use relative strength, without decibel targets or maximum-volume training.

Step **See it** also has a **Voice guide** below the chart: a painted cut-away head with the air channel from the voice box to the lips lit by a moving glow, small labelled markers (velum, tongue, tip, teeth, lips, jaw, larynx), and meters for **buzz** (voicing), **breath** (loudness) and the current pitch in Hz with its note name. **Hide** collapses it. While an example plays, it follows the target: the pitch shape raises or lowers the larynx, and the energy brightens the air. For spoken examples, the jaw, tongue and lower lip move through the example's sounds, with the current sound in IPA and a short tip. The sounds come from the CMU Pronouncing Dictionary, spread evenly over the clip, as in the Mouth guide, so the timing is rough. While you record, and when you replay your take, it shows your own pitch and loudness from the microphone: the larynx marker moves with your pitch relative to your own middle note, and the glow follows your loudness. It does not track your mouth shape. It is a teaching picture, not a measurement or a simulation of your vocal tract: no acoustic model runs, and lip rounding and the soft palate are not animated (nasal sounds light up the nose instead). The painting comes from [Voice Workshop](https://github.com/MithrilMan/voice-workshop) by Fabio Angela (Apache-2.0), bundled unmodified as **mac/voice-workshop-head.jpg** with its licence and notice in **mac/VOICE-WORKSHOP-LICENSE.txt**. The motion is a simplified rig of our own (the jaw turns about its joint, the tongue body and tip shift, the throat stretches as the larynx moves), loosely following the original's layout.

The Voice guide opens on a **dot face**: the same head seen from outside, facing right, drawn in white dots on the dark panel. Its jaw and lower lip open and close with the example's sounds, or with your loudness while you record or replay. Nothing else on it moves, and the air, tongue and larynx are not shown there; the meters beside it keep working. **Look inside** switches to the painted cut-away head described above, **Dot face** switches back, and the app remembers the choice. The dot look follows [Dither Veil](https://reactbits.dev/animations/dither-veil) from React Bits: the picture is turned into dots with the same Floyd–Steinberg error diffusion, tone curve and dot colour, rewritten in Swift, without its pointer effects. The grey picture under the dots is our own drawing, **mac/voice-dot-head.png**, made by **mac/make_dot_head.py** (run `.venv/bin/python mac/make_dot_head.py` to redraw it; it needs FFmpeg). Its outline is traced from the Voice Workshop painting so the two heads line up; the shading and features are ours. It is a rough teaching picture that opens the mouth more or less for each sound, not a likeness of anyone's mouth.

Choose **Record your voice**, then **Stop recording**, to see feedback and replay your take. Short recordings stop automatically after 6–14 seconds, depending on the exercise. Pitch, energy, emphasis, rhythm, and pause feedback are local practice estimates. Stress and rhythm use approximate time groups and energy, not recognized syllables; pause detection can also mistake quiet sounds for gaps. Pace feedback compares overall duration; replay to check whether the pace stays steady throughout. Articulation and connected speech use a sound-activity trace and guided listening, without phoneme grading: replay your take, then choose **Sounds clear · mark practised** when you’re satisfied.

Progress is separate for each technique, with no overall voice score. A matching estimated pattern marks a level practised; you can still retry it as often as you like. Progress is saved by the local engine in **data/voice-training.json**. Training recordings and playback copies are temporary: retrying, changing levels, or leaving the screen removes them. Saved ElevenLabs source audio is kept for reuse. They are not added to shadowing sessions. Spoken examples require the ElevenLabs CLI (`brew install elevenlabs/tap/elevenlabs`) and a signed-in account. Only exercise text is sent to ElevenLabs; your microphone recordings remain local. Stopping or leaving during generation stops playback preparation, but the current request may still complete, use credits, and be saved. Listen to check that generated stress, pauses, and intonation demonstrate the requested pattern; the charts remain approximate teaching guides. To use this screen after updating, quit the Mac app, stop any engine started in Terminal, run **Build Mac App.command**, then reopen the app.

## How it sounds

Under each phrase, a single line shows the speaker's voice going up and down, with each word placed where it is spoken. Bold words are the loudest ones, which are often, but not always, the stressed words. Soft bands marked "pause" show quiet gaps of 0.15 seconds or more. While audio plays, the word being spoken is highlighted.

In the Mac app, the phrase appears once as the main practice guide. Bold words are louder in the example (an estimate, not a syllable-stress assessment), a `|` marks a detected quiet gap between words, and a small arrow shows the estimated pitch direction at the end. During example playback, the current word is highlighted. Edited phrases without word timestamps still show the complete sentence, without word-level annotations. Recall hides the sentence and its word cues.

Listen, speed, repeat and Record sit directly below the sentence, followed by a position slider. After a take, Your take and Original → you appear in the same card. Show pitch detail expands a smaller chart with the example and your live or saved take; the detailed chart does not repeat the transcript. The sidebar button beside the session title hides or shows the phrases and feedback panel. The browser version keeps its existing chart and controls.

Below the controls, the Mac app's **Mouth guide** shows a glowing side view of a head (lips, tongue, jaw, soft palate and voice box) moving through each sound of the example while it plays, plus the lips from the front, the current sound in IPA and a short tip such as "Tongue tip between the teeth". Pause and drag the position slider to step through the sounds. It is a rough guide: the sounds come from the [CMU Pronouncing Dictionary](https://github.com/cmusphinx/cmudict) (American English, bundled as **mac/cmudict.dict** under its BSD-style licence in **mac/CMUDICT-LICENSE.txt**), with simple spelling rules for words it doesn't list, such as names. Words with several pronunciations use the dictionary's first one, which may not match the speaker's accent. Each word's sounds are spread evenly across its transcript timing. It does not track the speaker's real mouth. **Hide** collapses it. Its look follows [Chimera](https://github.com/jamesondh/chimera-vocal-synth) by Jameson Hodge (MIT); the drawing here is a simplified version of our own.

After recording, the Mac app shows one **Try this next** suggestion beside the sentence. It first picks a word that speech recognition did not match, then a substantial overall pace difference, then a different estimated ending; otherwise it suggests a rhythm practice exercise. **Hear this part** replays the word with its neighbours or the final words when timing is available; other suggestions replay the full example. Recall keeps the flagged word hidden. These cues use the existing estimates, not phoneme or syllable analysis. Pace suggestions use the take’s duration ratio at its recording speed, independently of the chart’s fitted timeline.

In the browser, three short tips sit under the line: which words to say more strongly, where the speaker pauses, and whether the voice goes up, goes down or stays flat at the end.

While you record, your own line is drawn over the speaker's in real time from the microphone. In Shadow mode it follows the original as it plays; in Listen and Recall it starts when you start speaking. After feedback is ready, your saved take stays on the line until you record again, stretched or squeezed to the speaker's length so the two shapes line up, and the browser’s tips show how many times you paused and how your voice ended. This is analysed on this Mac and is a visual guide, not a score.

## What the feedback means

- **Word accuracy** compares the recognized words in your take with the phrase text. It can flag missing or different words. It is not a phoneme-level pronunciation grade, and speech recognition can make mistakes.
- **Pace & rhythm** estimates similarity in duration and the loudness pattern across the phrase. Shadow mode accounts for the playback speed you selected.
- **Intonation** estimates similarity in relative pitch movement. It removes each voice's median pitch, so you do not need the same natural pitch as the speaker. It shows N/A when there is too little clear voiced audio.

Scores are transparent practice heuristics, not validated assessments. Use replay to judge what you actually hear. Music, overlapping speakers, microphone quality, and background noise can affect the results. Imported audio retains background sounds; this version does not separate vocals from music.

## Privacy and storage

Audio, recordings, model files, and lesson information stay in this folder's **data/** directory. YouTube imports contact YouTube. The speech model downloads from Hugging Face once; after it is cached, uploaded files and recordings can be processed offline. No audio is sent to a transcription provider. Voice Training sends its built-in example text to ElevenLabs when generating a new spoken example; it does not send your recordings. PDF import reads the PDF on this Mac, then sends the text it will voice (up to 20,000 characters) to ElevenLabs, where it is kept in your ElevenLabs history like any other generation; the PDF file itself and your recordings are not sent. Browser microphone permission is requested only when you click **Record a take**. The iOS and Android apps may contact Supabase (optional sign-in, account deletion, recording a verified Pro purchase) and the app store (billing); they never upload audio, recordings, transcripts or lessons, and no app collects analytics.

In the Mac app, open **Settings → Local storage** to see the file sizes for saved lessons and takes, including the guided sample. **Lesson files** includes lesson audio and metadata such as transcripts, edits and embedded feedback. **Take files** includes recording audio and separate take metadata. The totals exclude temporary files, Voice Training progress and cached examples, and speech models. Use **Refresh Usage** after changing your library and **Show Storage Folder** to open **data/** in Finder.

**Export Backup…** and **Restore Backup…** are under **Settings → Local backup** on Mac. In the browser on the Mac that runs the engine, use the backup buttons in **Your library**. Mac export asks for a new file outside **data/**. Browser export uses your browser’s download location or Save As preference.

The ZIP contains lesson metadata, transcripts and edits, the available phrase restore points and their progress, lesson audio, saved feedback and take WAVs, and Voice Training completions. Earlier backups can still be restored with the phrase metadata they contain. Older unlinked take WAVs are preserved on disk. Practice settings and last-phrase positions belong to each client. Jobs, tokens, temporary recordings, speech models and cached training examples are excluded.

Restore validates the whole archive and adds each new session as a complete folder. It skips IDs that already exist, keeps the guided sample already on the Mac (including that sample’s own takes), and adds only missing Voice Training completions. Takes from the backed-up guided sample join the current sample when their phrase has the same text and timing. Each take is added once with its audio, so restoring the same backup again adds nothing. Takes for other phrase versions, or without saved audio, are left out. On an interruption, retry the same backup to add any remaining sessions. Let current lesson jobs finish before restoring. Backups support up to 1 GiB, 25,000 files, and 16 MiB of metadata per session. Allow free space for the archive and staged files during restore.

**Delete session…** asks for confirmation before permanently removing the selected session folder, including its lesson audio, transcript, edits, recordings and feedback. Voice Training progress, cached examples and speech models are stored separately.

## YouTube imports

Use content you have permission to import. Links can fail because of YouTube access restrictions, unavailable videos, or changes to its download behaviour. Uploading an audio/video file is the fallback. This app does not request browser cookies or log into your YouTube account. YouTube's official API does not offer general audio extraction; see its [developer policy guide](https://developers.google.com/youtube/terms/developer-policies-guide). The local importer uses [yt-dlp](https://github.com/yt-dlp/yt-dlp), rather than the YouTube API.

Once the engine returns a job ID, refreshing the same browser tab or reopening the Mac, iOS or Android app checks the original import. If the connection drops, open the import form and choose **Check import status**. This checks the job without sending the file or link again. If the engine restarted or the connection dropped before the client received a job ID, check your library for a saved session before importing again.

## If something needs attention

- If the in-app browser cannot record, open the local address in Safari or Chrome, then grant microphone access.
- If the microphone was denied, enable it for this local address in your browser's website settings.
- If YouTube refuses a link, upload a file you can use instead.
- If the port is occupied, start with `SHADOW_PORT=8766` or stop the other copy.
- After an engine update, stop **Start Shadow Studio.command** with Control-C in its Terminal window, quit the Mac app, and reopen it. Rebuilding the Mac app does not restart an engine that was launched in Terminal. The Mac app now checks that the running engine matches this folder's current code and reports an outdated engine instead of silently reusing it. Use **Re-split phrases** to get new boundaries for existing sessions. It saves the previous set for restore and keeps linked recordings and feedback in **Take history**.
- On a different Mac, the launcher needs Python 3.12+ and FFmpeg. The launcher installs Python dependencies into its own environment when needed. Its initial setup needs an internet connection.

Speech transcription uses [faster-whisper](https://github.com/SYSTRAN/faster-whisper), with the English base model. No paid services are required.

The boundary changes follow the principle described in [stable-ts gap adjustment](https://github.com/jianfch/stable-ts#gap-adjustment): use the actual non-speech gap around adjacent words, rather than treating recognition timestamps as exact audio cuts. This app uses its existing loudness analysis and bundled Silero VAD for that step; it does not install stable-ts. [WhisperX](https://github.com/m-bain/whisperX) takes a different approach, adding a separate wav2vec2 forced-alignment model for word timing. That extra model and its dependencies are not included here.

## Verification on this Mac

The ElevenLabs integration has had Swift syntax checking only, with no paid generation, playback, build, or microphone testing. Voice Training has had Python and Swift syntax checking only. It has not been built, launched, or tested with a microphone; check example playback, all nine tabs, live recording, feedback, retry, and saved per-technique progress after rebuilding. The latest sentence-boundary and engine startup changes have had Python syntax checking only. Their playback accuracy and Mac startup behavior have not been tested; the checks below describe the earlier version. The Voice guide has had Swift type-checking only; it has not been built or run, so check its look and motion during example playback, recording and take playback after rebuilding.

Verified local upload, audio conversion, English transcription, automatic phrase boundaries, recording analysis and replay, silence rejection, persistence, phrase correction, and comparison at slower playback speeds. Browser checks covered phrase navigation, hidden-text recall, and the import form. Microphone capture still requires your browser permission when you first use it.

A real YouTube import attempt could not connect to YouTube from this execution environment, so successful direct downloading remains unverified here. The app reports the failure and offers file upload.
# shado-app
