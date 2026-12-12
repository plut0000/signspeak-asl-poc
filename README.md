# SignSpeak — learn ASL with your camera

A DECA EIP proof of concept. **v4.0 is a learning app:** bite-size ASL lessons
where the camera checks every sign live, with hearts, XP, stars, a daily streak
and confetti. The original translator is still there as **Free signing**
(`/translate`).

## Lessons (v4.0)

- `/` is the lesson path: 3 units, 6 lessons, unlocked in order.
- A lesson mixes *new sign* cards (how-to text, a tip, and a link to a video
  dictionary), camera checks, quick "which sign is this?" quizzes, and ends with
  a whole sentence. The first lesson (~3 min) starts with a hands-in-frame
  warm-up and ends with **HELLO · NAME · WHAT** → "Hi! What's your name?".
- **Checking.** Tap *Check my sign*, 3-2-1, sign, then drop your hands (or tap
  *Done*). Only MediaPipe landmarks go to `/api/check-sign`, which grades them
  against the sign the lesson asked for: *great* (model's top guess, ≥35%),
  *good* (≥12%, or top 3 with ≥5%), otherwise *miss* with what it looked like.
  Sentences are split at pauses and each sign must show up in order.
- **Hearts:** 3 per lesson; a miss costs one. "Couldn't see your hands" never
  does. Every camera step has a free **Skip** for bad lighting.
- Progress (XP, stars, streak) is saved in `localStorage` on the device.
- **Only signs the model knows are taught.** Of the suggested starter signs,
  only HELLO and EAT are in the 200-sign vocabulary; THANK YOU, HELP, ME/I,
  NEED, PLEASE, YES, NO and MORE are not, and fingerspelling is not either.
  `npm run verify:lessons` fails if a lesson uses a sign outside the model.
- Course content lives in `src/lib/course.ts`.

## The translator

Someone signs a short phrase in American Sign
Language on camera. A dedicated 200-class BiLSTM reads isolated signs from
MediaPipe landmarks; a longer clip is split at pauses so it can read several
signs in a row. Gemini only turns those glosses into a clean English sentence
(and the browser speaks it). If the classifier is unsure or landmarks fail, the
existing full-video Gemini interpret path still runs.

This is a **feasibility demo**, not production-grade ASL recognition and not a
substitute for a human interpreter.

**Demo v3.0.1:** dedicated model is the **200-class** RL ASL Citizen BiLSTM
(**~90.3%** test top-1, up from **~89.7%** after extra RL; supervised was
**~87.3%**; top-5 ~**98.1%**). Gemini video still translates signed songs from
**vision only** (mic off, audio stripped, prompts ignore soundtrack —
v2.1.3.1). Clips longer than one sign are split at pauses and read sign by
sign; when most of those signs are unclear, the clip uses Gemini video
instead. See `PATCH_NOTES.md`.

**License:** MIT. See `LICENSE`.

## What you can demo

1. Landing page explains the hybrid loop: webcam → landmarks → BiLSTM gloss → Gemini English → voice.
2. Camera preview after permission is granted.
3. Record / Stop (auto-stops after 30 seconds).
4. English translation on screen, plus predicted gloss + confidence (or the gloss sequence, e.g. HELLO · NAME · WHAT, for several signs) and whether the path was **Dedicated model** or **Gemini video**.
5. Automatic speech plus a **Replay voice** button.
6. Sign again / Clear.

Without a Gemini key, the dedicated path still returns dictionary English for a
confident gloss. The Gemini video path stays in labeled **mock translation**
mode so judges can click through the UX.

## Isolated-sign note for judges

Recording can stay ~15–30 seconds, but the BiLSTM was trained on **isolated**
ASL Citizen clips. Sign **one** vocab sign (hello, name, basketball, …), keep
both hands in frame, then stop. To sign **several** vocab signs, pause for
about half a second after each one (hold still or lower your hands).

Clips up to ~8 seconds and 120 landmark frames are read as one sign, exactly
as before. Longer clips (up to ~30 seconds / 900 frames) are split into
single-sign segments at those pauses and each segment goes through the same
confidence gates. When more than half the segments pass, the glosses become
one English sentence; otherwise the clip uses Gemini video. Fingerspelling,
songs, and conversation take that path too. The UI badge shows **Dedicated
model** vs **Gemini video** so a long clip is never presented as a vocab word
the model did not read.

### 200-class vocab

The previous 100 demo glosses are kept. Added in v3.0 (100 more): CHAIN,
CATEGORY, AUTISM, APPLE, AND, ALPHABET, BOTTLE, BORROW, BASEBALL CAP, BASKET,
BASEMENT, BACK OUT, EACH, DROWN, DODO, DANCE, DEPEND ON, CHASE, CHARACTER,
CLOSE, COOKIE, CHEEK, BEHAVIOR, BRAIDS, BOXING, CALL TTY, CANDY, CASTLE,
FILTER, FEW, GRENADE, GIFT, FOUR, FLUTE, HOPE, HELMET, LIPSTICK, FRACTION,
EMBARRASS, EGG BEATER, EXPERIENCE, FALLING ASLEEP, FARM, ENTER, ERASE, NORTH,
MOTORCYCLE, MAIL, MEASURE, MEDITATE, LOOK APPEARANCE, KANGAROO, KING, LAUGH,
LATER, RECORDING, RAIN, SERVE, SCARED, SHINY, SEW, SINK, SKATE, SLOW, SHOP,
SPEAKERS, SHH, PSYCHOLOGY, RED, RIGHT, SAME, PERSON, PEEKABOO, SUSPECT,
SURPRISE, STRANGE, STOMACH, STICKY, STEAL, TEAM, TEMPTATION, THAT, TEXT,
THINGS, THIEF, TRAIN, TRAVEL, TAKE CARE, SWITZERLAND, TWO, TROUBLE,
UNIVERSITY, VIEW, WEAR, VIDEO PHONE, WINK, WORK OUT, WORM, WRISTWATCH,
ZOOM OFF.

Earlier 100 (v2.1.3 and before): HELLO, NAME, WHAT, WHY, WORK, EAT, FINE,
UNDERSTAND, WANT, MORNING, NIGHT, BROTHER, FRIENDLY, FINISH, MAYBE,
IMPORTANT, HEALTH, DINNER, AFTER, BECAUSE, BASKETBALL, DOG, WHAT FOR, BELT,
HOSPITAL, MOVIE, FOREIGNER, BELIEVE, BEE, CHRISTMAS, SHAVE, PATIENT,
ELEVATOR, LETTUCE, RESEARCH, TYPE, RECENT, CANCEL, CLOUD, DEAF, MECHANIC,
PARTY, ROCKING CHAIR, DRAG, MICROSCOPE, DOWNSIZE, DARK, BITE, DEMAND,
BREAKFAST, EDIT, AXE, LUNCH, NOON, RIVER, THIRD, CALENDAR, SPECIAL, TAKE
OFF, DECIDE, CANCER, TWINS, LOCK, GUESS, CONFUSED, BACKPACK, HALLOWEEN,
HURDLE TRIP, THEY, DEVELOP, APPEAR, ALARM, ACTION, BOWL, DISAPPEAR, CLEAR,
CITY, COCA-COLA, CONCEPT, CORN, COVER UP, CHANNEL, CHOCOLATE, BRAVE,
CABINET, BUTTERFLY, CANCELLATION, HAMMER, GULLIBLE, GREECE, GREEN, FUTURE,
HUSBAND, HEARING, LIGHTER, FAULT, EUROPE, EXPLANATION, EGYPT, PAIN.

Dataset labels with trailing digits (`WHAT1`, `BASKETBALL1`, `WHATFOR1`,
`LUNCH1`, `HURDLE-TRIP1`, `WRISTWATCH3`, …) are shown in the UI without
those digits. Concatenated brands and phrases become Title Case
(`COCACOLA` → Coca-Cola, `TAKEOFF1` → Take off).

## Run it

```bash
npm install
cp .env.example .env.local
npm run dev
```

Open [http://localhost:43127](http://localhost:43127).

Optional model / routing checks (no webcam):

```bash
npm run verify:model
npm run verify:routing   # includes segmentation + several-signs routing
npm run verify:skip-copy
npm run verify:lessons   # course content, lesson grading, streak math
npm run verify:gemini
# with the app running:
npm run verify:api
npm run verify:check-api # lesson sign checks against the real model
```

## Run it on iPad or Mac

**Native Swift app (offline):** `swift/SignSpeak.swiftpm` is a SwiftUI app
playground with on-device Vision tracking and the sign model running in
Swift. Open it in Xcode or Swift Playgrounds. See [swift/README.md](swift/README.md)
for the Mac checklist. The section below is the web app wrapped in a
Capacitor shell, which needs the Next.js server.


SignSpeak is also an app. Recognition still runs on a SignSpeak server (the
ONNX model and the Gemini key never ship inside the app), so first deploy the
web app (Vercel works as-is) or run `npm run dev` on the Mac.

**Quickest: install from Safari.** Open the server's `/demo` page in Safari,
then use Share → **Add to Home Screen** on iPad or File → **Add to Dock** on a
Mac (works on Intel Macs too). It opens full screen, straight to the camera.

**Native app (Xcode, iPad + Apple silicon Mac).**

```bash
npm install
npm run ios:sync      # copies the launcher and config into ios/
npm run ios:open      # opens ios/App/App.xcodeproj in Xcode
```

In Xcode, pick your team under *Signing & Capabilities*, then run on an iPad,
the iPad simulator, or **My Mac (Designed for iPad)**. On first launch the app
asks for the server address and remembers it (use `localhost:43127` with
`npm run dev` on the same Mac; the simulator has no camera, the Mac does).
To change it later, tap **Change server** in the app's footer.

To ship a build that always opens one server, bake the address in:

```bash
SIGNSPEAK_SERVER_URL=https://your-signspeak.vercel.app npm run ios:sync
```

Notes:

- iPad apps need an `https` server, except `localhost` on the same Mac. A
  plain `http://192.168…` address will not get camera access.
- The camera permission text lives in `ios/App/App/Info.plist`.
- `npm run icons` re-renders the app, PWA and launch-screen images from
  `assets/app-icon.svg` (needs Playwright's Chromium).
- Debug the web view from Safari → Develop → your iPad / Mac.

## Add a free Gemini API key

Live Gemini cleanup / video fallback needs a Google AI Studio key. The key is
read **only on the server**. It is never sent to the browser.

1. Create a key at [Google AI Studio](https://aistudio.google.com/apikey).
2. Put it in `.env.local`:

```bash
GEMINI_API_KEY=your_key_here
```

`GOOGLE_GENERATIVE_AI_API_KEY` is accepted as an alias. Restart `npm run dev`
after changing env vars.

Optional:

```bash
GEMINI_MODEL=gemini-3.1-flash-lite
DEDICATED_ASL_ENABLED=true
DEDICATED_ASL_THRESHOLD=0.55
# DEDICATED_ASL_MARGIN=0.15
# DEDICATED_ASL_MAX_MS=8000
# DEDICATED_ASL_MAX_FRAMES=120
# Set to false to send every clip over the single-sign budget to Gemini video.
# DEDICATED_ASL_SEQUENCE_ENABLED=true
```

`/api/status` reports mock vs live and the dedicated-model label. It does not
expose Gemini model names or routing thresholds.

## Hybrid pipeline

```
webcam clip
  ├─ MediaPipe Pose + Hands (browser, Tasks JS)
  │    75 landmarks × xyz → shoulder-center / shoulder-width norm
  │    resample to 200 → flatten 225 + velocities 225 = 450
  │    if clip ≤ ~8s and ≤ 120 frames (one sign)
  │         ONNX BiLSTM on the server (onnxruntime-node, CPU)
  │         if max softmax ≥ 0.55 and top-1 − top-2 ≥ 0.15 and entropy is low
  │              → Gemini gloss→English (or dictionary if no key)
  │    else if clip ≤ ~30s and ≤ 900 frames (several signs)
  │         split at pauses (wrists still or hands down ≥ 400 ms);
  │         motion runs over ~4s → 2s sliding windows; ≤ 120 frames each
  │         BiLSTM + the same gates on every segment, merge repeats
  │         if more than half the segments pass
  │              → Gemini glosses→English sentence (or dictionary if no key)
  └─ else / missing hands / too few frames / tracker failed / unsure softmax
       existing Gemini full-video interpret (or mock)
```

Weights live in `models/asl-citizen-bilstm200/`. Production inference uses the
v3.0.1 RL graph (`asl_citizen_bilstm200_rl.onnx` +
`asl_citizen_bilstm200_rl.onnx.data`). The `.pt` checkpoint is kept alongside
for reference. Architecture is the same backbone as the 20-, 50-, and
100-class models: Linear 450→128, 2-layer bidirectional LSTM (h=128),
attention pool, Linear→200. Reported test top-1 is **90.29%** (90.287%;
supervised CE was ~87.3%, first RL was ~89.7%). Top-5 is ~**98.1%**. The earlier
100-class v2.1.3 weights remain in `models/asl-citizen-bilstm100/`; 50-class
v2.1.2 in `models/asl-citizen-bilstm50/`; 20-class v2.1 in
`models/asl-citizen-bilstm20/`.

No extra secrets and no GPU box. Inference is small enough for Vercel Node
functions (`onnxruntime-node` + traced ONNX file).

## Landmark-parity risks

Training used processed ASL Citizen keypoints `(T, 75, 3)` after dropping the
4th (visibility) channel, then shoulder-center subtraction, shoulder-width
scale, length-200 resample, and first-order velocities. Live capture uses
**MediaPipe Tasks** Pose + Hands, not the older Holistic graph that likely
produced the Kaggle PKLs.

Remaining risks (accuracy can drop silently if these differ):

- Tasks vs Holistic `z` scale and handedness labels.
- Missing hands stored as zeros, then normalized with the body (same as “apply
  the transform to the whole skeleton,” but not independently verified against
  a training `.npy` shard).
- Linear time resample vs whatever pad/truncate the HF preprocessor used.
- Webcam framing, fps, and motion blur vs the isolated-sign studio videos.

If landmarks look poor, the app **falls back** to Gemini video instead of
forcing a bad gloss.

## How to present for DECA

1. Start the app (`npm run dev`).
2. On the landing page, explain: isolated-sign model first, Gemini for English
   cleanup and for anything the classifier is not sure about.
3. Open **Camera demo**. Allow the webcam. Unmute speakers.
4. Sign a single vocab sign (hello is the easiest). Keep hands in frame.
5. Point to the **Dedicated model** badge, gloss + confidence, then the spoken
   English. Then sign two or three vocab signs with a short pause after each
   to show the gloss sequence and the sentence. Sign something outside the
   list, hide your hands, or sign a song to show **Gemini video** fallback.
6. Be explicit about limits: 200 glosses, signs read one at a time (with
   pauses, not fluent signing), not a certified interpreter.

**Backup if the room has no key or weak Wi-Fi:** leave `GEMINI_API_KEY` empty.
A confident dedicated prediction still shows dictionary English. Otherwise the
yellow mock banner appears and a sample sentence is returned.

## Project layout

- `src/app/page.tsx` — lesson path (home)
- `src/app/lesson/[id]/page.tsx` + `src/components/lesson-player.tsx` — a lesson
- `src/app/api/check-sign/route.ts` + `src/lib/sign-check.ts` — live lesson grading
- `src/lib/course.ts` / `src/lib/progress.ts` — lessons, XP, streak
- `src/app/about/page.tsx` — about / how the pipeline works
- `src/app/translate/page.tsx` — free-signing translator (camera studio)
- `src/app/api/interpret/route.ts` — dedicated ONNX path + Gemini fallback
- `src/app/api/status/route.ts` — mock mode + dedicated model label
- `src/lib/asl-preprocess.ts` / `asl-infer.ts` — landmark contract + ONNX
- `src/lib/sign-segmentation.ts` / `asl-sequence.ts` — split long clips into signs, read them in order
- `src/lib/mediapipe-landmarks.ts` — browser Pose + Hands
- `src/lib/gemini.ts` — gloss cleanup, video interpret, mock payload
- `src/lib/tts.ts` — `window.speechSynthesis`
- `models/asl-citizen-bilstm200/` — v3.0.1 RL ONNX (default), labels, reports
- `models/asl-citizen-bilstm100/` — earlier 100-class v2.1.3 RL weights (reference)
- `models/asl-citizen-bilstm50/` — earlier 50-class v2.1.2 RL weights (reference)
- `models/asl-citizen-bilstm20/` — earlier 20-class v2.1 RL weights (reference)
- `ios/` — Xcode project for the iPad / Mac app (Capacitor 8)
- `app-shell/` — the app's bundled launcher and offline page
- `capacitor.config.ts` — app id, server URL, navigation rules
- `src/app/manifest.ts` — installable web app (Add to Home Screen / Dock)
- `PATCH_NOTES.md` — judge-facing notes (also shown on the landing and demo pages)

No auth, no database, no paid text-to-speech. Browser Web Speech API handles
voice.
