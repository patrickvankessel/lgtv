# VOICE → OWN LLM (idea / investigation queue, 2026-12-15)

Goal: press the remote's mic button and have the TV do speech→text→action
against *our own* stack (own API key), instead of LG's cloud voice service.
"Idea" status — investigate after the stub bisect + traffic monitoring.

## What we know (from the 2026-12-15 stub work)

- The TV's voice stack: `voiceinput`, `voiceinput_network`,
  `voiceinput_preprocessor`, `voiceinput_hidraw`, `voiceinput_sound`,
  `voiceconductor`, `voiceclick`, `nlpmanager`, `performer` + the
  `com.webos.app.voice` app (units: `voiceinput.service`,
  `voiceconductor.service`). All currently un-stubbed (running).
- Mic button audio arrives via the remote (BLE HID); `voiceinput_hidraw`
  suggests the mic/HID events are owned by that daemon, not plain
  `/dev/input` (the inputhook stack may not see the button — verify).
- The native flow: audio → LG cloud ASR → text → `nlpmanager` intents →
  actions. LG's voice cloud domains are currently **not** in the blocklist.

## Approaches, most promising first

**A. Intercept the native result (least work, LG still sees audio).**
If the native pipeline still works, the recognized text likely crosses the
luna bus (voiceconductor/nlpmanager signals). Watch with `ls-monitor` during
a mic press; if the text is on the bus, subscribe and route it to our LLM /
actions. Cheap; conflicts with the privacy goal (LG gets the audio).

**B. Full custom capture → our ASR (the actual goal).**
Mic press → capture audio on the TV → send to our ASR (Whisper API or
similar with own key) → text → our action. Pieces:
- Detect the mic button (probe keycodes like the HOME key was probed; check
  whether it reaches `/dev/input` or only `voiceinput_hidraw`).
- Capture audio: find the device `voiceinput_sound` opens
  (`ls -l /proc/<pid>/fd | grep -i snd`); test a concurrent reader; else tap
  the daemon's audio path / webOS audio capture API if one exists.
- Record a short clip (raw PCM + WAV header, node/sh), POST to the ASR API
  over HTTPS (TV has outbound network; the NAT'd VM does not).
- Local ASR (whisper.cpp) unlikely: C1's CPU/RAM too weak for useful speed.

**C. Replace only the NLP stage.**
Keep LG ASR (free text), swap the intent/answer layer for our LLM. Same
privacy caveat as A; simpler than B if the bus carries the text.

## Output / action side (applies to all)

- **Toast**: `luna://com.webos.notification/createToast` — quick "You said:
  …" / answer display, no app changes.
- **Launcher overlay**: our launcher is ours — add a voice result card (poll
  the loopback helper, same pattern as `launcher-service.js`).
- **Launch actions**: e.g. open YouTube/Store with the query (deeplink
  support TBD per app), or any luna-launchable target.

## Building blocks we already have

- Root + node on the TV; loopback-helper pattern (root service + page fetch);
  lginputhook keybind pattern; persistent log dir; the inputhook probe
  (`watcher.js --probe`) for discovering keycodes.

## Open questions / first probes (later)

1. Mic keycode + where it surfaces (probe; check `voiceinput_hidraw`).
2. Which audio device the voice daemons open; can we read it concurrently?
3. Does the recognized text hit the luna bus? (`ls-monitor` during a mic use)
4. Toast API availability from our scripts.
5. If we go custom: block LG's voice cloud endpoints (find them via the
   traffic-monitoring work) so audio can't leave to LG.
6. Privacy note: approach B sends audio to our ASR provider (own key) —
   that's the intended trade; A/C send audio to LG.
