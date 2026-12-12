# SignSpeak patch notes

## Swift app (iPad / Mac, for the Swift Student Challenge)

A native SwiftUI version of the lessons lives in `swift/SignSpeak.swiftpm`
(an app playground, 3.2 MB). It runs fully offline: Apple Vision tracks the
body and hands, and the 200-sign BiLSTM runs in Swift with Accelerate, using
weights exported from the ONNX file. Same course, hearts, XP, streak, stars,
confetti and skip on every camera step. With no camera it falls back to
self-checked practice. The non-UI code is checked against the web pipeline
(`cd swift && swift run -c release core-checks`); the SwiftUI part still
needs its first build in Xcode. See `swift/README.md`.

## Version 4.0 — Learn ASL with lessons

SignSpeak is now a learning app. The home page is a lesson path; the old
camera translator lives on as **Free signing** at `/translate` (`/demo`
redirects there).

**Lessons.** Three units, six lessons: *Say hi* (hello, name, what; fine,
understand), *Everyday words* (want, eat; morning, night, work) and *Short
sentences* (pain, hospital; finish). Each lesson mixes "new sign" cards,
camera checks, quick quizzes and ends with a full sentence. The first lesson
starts with a camera warm-up and ends with "Hi! What's your name?".

**Live checks.** `/api/check-sign` grades landmarks only (no video upload)
against the sign the lesson asked for. A sign passes if the model ranks it
first with ≥35% (great), or ≥12% / top-3 with ≥5% (good). Sentences are
split at pauses and each sign must appear in order. No hands in frame is
"unclear", not a mistake.

**Game layer.** 3 hearts per lesson, XP (half XP for a retry), 1–3 stars,
a daily streak, confetti, and a free skip on every camera step. Progress is
stored in localStorage on the device.

**Why these signs.** Only signs in the model's 200-sign vocabulary can be
checked. Of the first-lesson ideas (hello, thank you, help, me/I, need,
please, yes, no, eat, more), only HELLO and EAT are in it, so the course uses
other everyday signs the model knows. Fingerspelling is not in the model
either, so the alphabet warm-up became a hands-in-frame warm-up.

## Version 3.2 — SignSpeak on iPad and Mac

The dedicated model (v3.0.1, 200-class RL BiLSTM) and the routing gates did
not change. This release makes the studio work as an app and fixes the bugs
that showed up on iPad and Safari.

**App.** `ios/` is an Xcode project (Capacitor 8) for iPad. The same build runs
on Apple silicon Macs as a "Designed for iPad" app. It opens your SignSpeak
server (Vercel, or `npm run dev` on the same Mac), because recognition still
runs on the server. A small bundled launcher asks for the server address once;
`SIGNSPEAK_SERVER_URL` bakes one in instead. The web app is also installable:
Add to Home Screen on iPad, Add to Dock on any Mac with Safari.

**Fixes.**
- Speech on iPad and Safari: the English arrived after the upload, outside the
  tap, so Safari dropped it silently. Tapping Start signing now unlocks speech.
- "The browser could not play speech" no longer appears when speech is simply
  cancelled (Clear, Sign again, or a new translation).
- If iPadOS ends the camera (app switch, cover closed, another app), the studio
  says so and turns it back on when you return, instead of a frozen preview.

**Studio.** A 3-second countdown (toggle, on by default) before recording;
Space starts and stops signing on a Mac, Escape cancels the countdown; the
screen stays awake while the camera is on; "This session" lists every
translation with its own replay button; a shorter mock-mode note; larger
touch targets on the switches; and the layout respects the iPad safe areas.

## Version 3.1.1 — Long clips reach Gemini; phrases are less brittle

A real multi-sign webcam test after 3.1 could split into four pieces that
all failed the isolated-sign gates, then fail Gemini video as well. This
release keeps long clips small enough to upload, retries a wrong container
type, and loosens only the several-signs path.

**Uploads.** The camera records at 640×480 / 15 fps / 480 kbps so a 30-second
clip stays under Vercel’s ~4.5 MB body limit. The server still rejects
oversized bodies before `formData()`, and the studio refuses a blob that is
already too large.

**Gemini video.** Magic-byte sniffing no longer 400s an unknown container.
The claimed MediaRecorder type is a hint; if Gemini rejects the mime, the
same bytes are retried once as the other type (webm ↔ mp4).

**Several signs.** Pause padding is ~280 ms and does not swallow the next
sign. Wrist twitches under ~600 ms are dropped. Sequence gates are 40% /
0.08 / 0.88. Two clear signs out of four is enough; otherwise soft top-1
guesses can still go to Gemini text cleanup. Isolated-sign gates stay 55% /
0.15 / 0.75.

**Errors.** Failed long-clip translation no longer mentions Google. One tip:
pause between signs, or sign one word under ~8 seconds.

## Version 3.1 — Several signs in a row

The dedicated model is still the **v3.0.1** 200-class RL BiLSTM. Weights and
labels did not change. What changed is routing: a longer clip can be read as
several isolated signs instead of skipping straight to Gemini video.

**How to sign a short phrase.** Pause about half a second after each vocab
sign (hold still or lower your hands). The studio shows the glosses in order
(HELLO · NAME · WHAT) and one English sentence.

**Routing.** Clips up to **8 seconds / 120 frames** stay on the one-sign path.
Longer clips up to **~30 seconds / 900 frames** are split at pauses; motion
runs over ~4 seconds fall back to 2-second sliding windows. Each segment is
at most 120 frames and must pass the same gates (confidence ≥ 55%, margin ≥
0.15, entropy ≤ 0.75). Consecutive duplicate glosses merge. If more than half
the segments pass, Gemini only cleans the gloss list into English. If most
segments fail, the clip uses Gemini video as before.

**What did not change.** Isolated-sign gates, mute soft-fail, visual-only
song prompts, and the 200-word list. `DEDICATED_ASL_SEQUENCE_ENABLED=false`
restores the old “long clip → Gemini video” skip.

**Also in this release.** `/api/interpret` is rate-limited per IP, Gemini
calls are capped per request so fallbacks finish before the 120-second
function limit, uploads follow Vercel’s ~4.5 MB body limit, and the client
MIME type is not trusted. `/api/status` no longer reports routing thresholds
or the Gemini model name.

## Version 3.0.1 — Extra RL on the 200-class BiLSTM

The dedicated isolated-sign classifier keeps the same **200** ASL Citizen
signs. Extra RL fine-tuning replaces the v3.0 weights. The word list is
unchanged.

### Accuracy (held-out test)

| | Top-1 | Top-5 |
| --- | --- | --- |
| Supervised CE | 87.25% | 98.14% |
| v3.0 (first RL) | 89.70% | 98.20% |
| **v3.0.1 (extra RL)** | **90.29%** | 98.14% |

Exact test top-1 is **90.287%** (~**90.3%**, up from ~**89.7%**). Top-5 stays
around **98.1%**. Metrics: `rl_report_v3_more3.json` and
`v3_more3_rl_summary.json`. The v3.0 report remains in `rl_report_v3.json`.

### Isolated-sign budget

A slightly slow one-word demo still uses the custom model. Clips longer than
**8 seconds** or **120** landmark frames skip BiLSTM and use Gemini video.
Songs and other long clips stay on Gemini. If Gemini cannot read a clip the
custom model skipped for length, the error asks for one word under ~8 seconds
instead of brighter lighting.

### What did not change

- Isolated-sign only — not continuous signing
- Same 200 classes; no vocabulary dump in the empty state
- Same pipeline: landmarks → ONNX BiLSTM → Gemini English cleanup
- Songs and other long clips still **skip dedicated inference** and use
  Gemini full-video (budget above)
- Uncertain BiLSTM predictions (confidence below 55%, top-1 vs top-2
  margin below 0.15, or normalized entropy above 0.75) also fall back to
  Gemini video, and the UI still shows why the custom model was skipped
- **v2.1.3.1 Gemini visual-only stays:** mic off, audio stripped, lyric-first
  silent-clip prompts, no gang-sign or screen-recording lectures, flash-lite
  long-clip path. Mute / audio-strip failures still soft-fail

### Production weights

`/api/interpret` still loads
`models/asl-citizen-bilstm200/asl_citizen_bilstm200_rl.onnx` plus the sidecar
`asl_citizen_bilstm200_rl.onnx.data`. Those files, and the `.pt` checkpoint,
are the v3.0.1 RL weights. `/api/status` reports `version: "3.0.1"` and
`Model v3.0.1 (RL) 200-class`.

## Version 3.0 — 200-class RL ASL Citizen BiLSTM

The dedicated isolated-sign classifier now ships the **full 200-class** ASL
Citizen vocabulary with RL-fine-tuned BiLSTM weights. A 150-class fallback
was **not** needed.

### Accuracy (held-out test)

| | Top-1 | Top-5 |
| --- | --- | --- |
| Supervised CE | 87.25% | 98.14% |
| **v3.0 (RL)** | **89.70%** | 98.20% |

About **+2.5 points** top-1 after REINFORCE + a light cross-entropy mix.
Top-5 stays around **98%**.

### What did not change

- Isolated-sign only — not continuous signing
- Same pipeline: landmarks → ONNX BiLSTM → Gemini English cleanup
- **v2.1.1 long-clip routing stays:** clips longer than ~5 seconds, or
  landmark sequences longer than a typical isolated sign (~80 frames),
  **skip dedicated inference** and use Gemini full-video
- Uncertain BiLSTM predictions (confidence below 55%, top-1 vs top-2
  margin below 0.15, or normalized entropy above 0.75) also fall back to
  Gemini video
- **v2.1.3.1 Gemini visual-only stays:** mic off, audio stripped, lyric-first
  silent-clip prompts, no gang-sign or screen-recording lectures, flash-lite
  long-clip path

### Production weights

v3.0 loaded `models/asl-citizen-bilstm200/asl_citizen_bilstm200_rl.onnx` plus
the sidecar `asl_citizen_bilstm200_rl.onnx.data`. v3.0.1 replaces those files
in place. Metrics for this release stay in `rl_report_v3.json` and
`v3_summary.json`.

## Version 2.1.3.1 — Visual-only song translation (faster, quieter)

Long clips still go to **Gemini video**. This patch changes *how* that path
talks and how fast it is — not *when* it is used. The v2.1.3 100-class dedicated
path and long-clip routing stay as they are on main.

**Tone and lyrics**

- Assume the user wants ASL → English. Signed songs should return the **lyric
  lines** (or the closest English of the signed song), not a caption about the
  video.
- Never label gestures as gang signs, slang crews, or crime. Never lecture
  that the user is screen-recording or watching someone else.
- If signing truly cannot be read, show a short polite unclear line. The UI
  badge is **Signing unclear**, and inflammatory Gemini text is stripped so it
  cannot pair with that badge.

**Visual-only (no soundtrack leak)**

- Camera and MediaRecorder stay **mic off** (video tracks only).
- The interpret API remuxes with ffmpeg (`-an`) when an audio track is present,
  so Gemini never receives song audio.
- Prompts tell the model to ignore audio entirely and translate from visible
  signing / signed on-screen words only.

**What got faster**

- Video interpret uses **flash-lite** models only (default
  `gemini-3.1-flash-lite`); slower full-flash fallbacks are skipped.
- One attempt per model (no 5× SDK retry). No second “lyric focus” call when
  the first answer already looks like lyrics or a signed message.
- Sample video at **8 fps** and disable thinking (`thinkingBudget: 0`).
- Long-clip UI says “Translating the signed song or phrase…” as soon as
  processing starts — it does not fake a shorter wait.

The v2.1.3 **100-class** RL weights and v2.1.1 long-clip routing are unchanged.

## Version 2.1.3 — 100-class RL ASL Citizen BiLSTM

The dedicated isolated-sign classifier now ships a **100-class** RL-fine-tuned
BiLSTM. The original 50 demo glosses are kept, plus 50 more high-frequency ASL
Citizen classes.

### Accuracy (held-out test)

| | Top-1 | Top-5 |
| --- | --- | --- |
| Supervised CE | 88.2% | ~98% |
| **v2.1.3 (RL)** | **88.9%** | ~98% |

About **+0.7 points** top-1 after REINFORCE + a light cross-entropy mix.

### What did not change

- Isolated-sign only — not continuous signing
- Same pipeline: landmarks → ONNX BiLSTM → Gemini English cleanup
- **v2.1.1 long-clip routing stays:** clips longer than ~5 seconds, or
  landmark sequences longer than a typical isolated sign, **skip dedicated
  inference** and use Gemini full-video
- Uncertain BiLSTM predictions (confidence below 55%, small top-1 vs top-2
  margin, or high entropy) also fall back to Gemini video

### Production weights

`/api/interpret` loads `models/asl-citizen-bilstm100/asl_citizen_bilstm100_rl.onnx`
plus the sidecar `asl_citizen_bilstm100_rl.onnx.data`. The `.pt` checkpoint is
kept alongside for reference. Metrics: `rl_report_v213.json`.

## Version 2.1.2 — 50-class RL ASL Citizen BiLSTM

The dedicated isolated-sign classifier now ships a **50-class** RL-fine-tuned
BiLSTM. The original 20 demo glosses are kept, plus 30 high-frequency ASL
Citizen classes.

### Accuracy (held-out test)

| | Top-1 | Top-5 |
| --- | --- | --- |
| Supervised CE | 87.4% | ~99% |
| **v2.1.2 (RL)** | **89.7%** | ~99% |

About **+2.4 points** top-1 after REINFORCE + a light cross-entropy mix.

### What did not change

- Isolated-sign only — not continuous signing
- Same pipeline: landmarks → ONNX BiLSTM → Gemini English cleanup
- **v2.1.1 long-clip routing stays:** clips longer than ~5 seconds, or
  landmark sequences longer than a typical isolated sign, **skip dedicated
  inference** and use Gemini full-video
- Uncertain BiLSTM predictions (confidence below 55%, small top-1 vs top-2
  margin, or high entropy) also fall back to Gemini video

### Production weights

`/api/interpret` loads `models/asl-citizen-bilstm50/asl_citizen_bilstm50_rl.onnx`
plus the sidecar `asl_citizen_bilstm50_rl.onnx.data`. The `.pt` checkpoint is
kept alongside for reference. Metrics: `rl_report_v212.json`.

## Version 2.1.1 — Long clips use Gemini video

The dedicated 20-class BiLSTM is an **isolated-sign** classifier. Long or
continuous videos (songs, conversation, multi-sign phrases) used to be
resampled to length 200 and still emitted one of 20 glosses — often a sticky
wrong word such as **EAT**. Gemini cleanup then turned that gloss into an
English sentence about eating.

**v2.1.1 routing:**

- Clips longer than ~5 seconds, or landmark sequences longer than a typical
  isolated sign, **skip dedicated inference** and use Gemini full-video.
- Short one-sign-like clips can still use BiLSTM → Gemini English cleanup when
  confidence is high (default ≥ 55%), the top-1 vs top-2 margin is clear
  (≥ 0.15), and softmax entropy is not too high.
- The UI still labels **Dedicated model** vs **Gemini video**. A long clip is
  not shown as a single vocab word.

v2.1 RL weights are unchanged.

## Version 2.1 — RL fine-tune (20-word ASL Citizen BiLSTM)

The dedicated isolated-sign classifier now ships the RL-fine-tuned v2.1 weights
(REINFORCE + a light cross-entropy mix). Vocabulary is unchanged: still the
same **20 isolated signs**.

### Accuracy (held-out test)

| | Top-1 | Top-5 |
| --- | --- | --- |
| v2.0 (supervised CE) | 77.3% | ~99% |
| **v2.1 (RL)** | **82.8%** | ~99% |

About **+5.5 points** top-1. Top-5 stays around 99%.

### What did not change

- Still 20 isolated signs (not 50 — that is v2.2 later)
- Same pipeline: landmarks → ONNX BiLSTM → Gemini English cleanup
- Low-confidence or missing landmarks still fall back to Gemini video

### Production weights

`/api/interpret` loads `models/asl-citizen-bilstm20/asl_citizen_bilstm20_rl.onnx`
plus the sidecar `asl_citizen_bilstm20_rl.onnx.data`. The `.pt` checkpoint is
kept alongside for reference. Metrics: `rl_report_v21.json`.
