# SignSpeak for iPad and Mac (Swift)

A native SwiftUI rebuild of SignSpeak's lessons for the Swift Student Challenge.
It works fully offline: the camera, hand tracking and sign model all run on the
device. There is no server, no network call and no account.

```
swift/
  SignSpeak.swiftpm/        ← the app playground. Zip and submit this folder (3.2 MB).
    Package.swift           app settings: name, icon, camera permission text, iOS 17+
    App/                    SwiftUI screens, camera + Vision tracking
    Core/                   model, preprocessing, segmentation, grading, course, progress
                            (no UIKit, so it also builds and runs on Linux)
    Resources/              bilstm200.bin (the sign model, 3.07 MB), labels.json
    Assets.xcassets/        app icon
  Package.swift + Checks/   command-line checks for Core (not part of the app)
  tools/                    export_weights.py and make-fixtures.ts (how the model file and test data were made)
```

## What's in the app

- **Lesson path:** 3 units and 6 lessons, the same course as the web app, with stars, unlocks, XP and a daily streak saved on the device.
- **Lessons:** learn cards, live camera checks, quizzes and a closing full sentence; 3 hearts, half XP on a retry, and confetti plus stars at the end.
- **Skips:** every camera step has a **Can't sign now** button (bad light, no room, someone asleep). A take the app couldn't read ("we couldn't see your hands") never costs a heart.
- **No camera:** in the Simulator, with no camera, or with camera access off, the camera steps turn into self-checked practice ("I signed it"), so the whole lesson can still be finished.
- **The judge demo is lesson 1, "Hello there":** a camera warm-up, hello, name and what, two quizzes, then the sentence *"Hi! What's your name?"* (HELLO NAME WHAT). It takes about 3 minutes.

### Design

- **Native look:** Apple's own system surfaces and controls (capsule buttons, materials, `ContentUnavailableView`), in both light and Dark Mode.
- **One accent:** a blue taken from the Deaf flag. Green and red only mean right and wrong.
- **Signs as glosses:** every sign is written as an ASL gloss in capitals (HELLO, NAME, WHAT), set in Apple's New York serif, the way ASL is written down. A sentence step shows the gloss line in ASL word order, with each sign marked as it's graded.
- **Lesson path:** each unit is a route of lessons joined by a line. Done lessons are filled in, and the next one is highlighted.
- **Progress in a lesson:** one segment per step, and three heart icons.

### How a sign is checked (all on device)

1. AVFoundation front camera, 640×480, un-mirrored, rotated upright.
2. Apple Vision `VNDetectHumanBodyPoseRequest` and `VNDetectHumanHandPoseRequest` (2 hands), about 15 times a second.
3. `PoseMapping` packs the Vision points into the 75-joint MediaPipe layout the model was trained on (33 pose joints, then 21 per hand).
4. The take is split into signs at pauses (`Segmentation`), then resampled to 200 frames, centered on the shoulders, scaled by shoulder width, and velocities are added (`Preprocess`).
5. The 200-sign BiLSTM (`SignModel`: Linear → 2-layer bidirectional LSTM → attention → Linear) scores each piece, using Accelerate's `vDSP_mmul`.
6. `SignCheck` grades it the same way as the web app:
   - **great:** the target is the top guess at 35% or more.
   - **good:** the target is at 12% or more, or in the top 3 at 5% or more.
   - **Sentences:** the signs must be found in order.

### Why there's no Core ML file

The brief asked for the model converted to Core ML. I didn't do that. Converting needs `coremltools`, which needs macOS to run and check the result, so the conversion couldn't be verified here. Instead the network is about 150 lines of Swift (`Core/SignModel.swift`) reading weights exported straight from the ONNX file. That code is verified against onnxruntime: the largest probability difference is 1e-6. It's also arguably a better showcase of "your own Swift" for the challenge. If you'd still rather use Core ML, see the end of this file.

## Checked here (Linux, Swift 6.1)

- `cd swift && swift run -c release core-checks` passes. It runs the Swift `Core` code on five clips and compares every step with the web app's own pipeline (TypeScript preprocessing and segmentation, onnxruntime model, grading). Features, segments and verdicts all match, and every one of the 200 probabilities matches to within 1e-6.
- It also checks:
  - The Vision → MediaPipe mapping: hand slots, filled pose joints, and joints Vision missed.
  - The course: every checked sign is one of the model's 200.
  - The streak, star and XP rules.
- `Core` also type-checks in strict Swift 6 mode.
- The UI files (`App/`) passed a syntax check only. SwiftUI, AVFoundation and Vision don't exist on Linux, so **nothing in `App/` has been compiled or run yet.**

## Exactly what to check on your Mac

1. **Open it.** Double-click `swift/SignSpeak.swiftpm`; it opens in Xcode (16 or newer; the 2027 rules say Xcode 27) or in Swift Playgrounds 4.7+ on iPad or Mac. Don't open `swift/Package.swift`: that's only the test runner.
2. **Signing.** Xcode → the SignSpeak target → Signing & Capabilities: pick your personal team. `teamIdentifier` in `Package.swift` is left empty for this, and Xcode may fill it in.
3. **Build** (⌘B). I couldn't compile the SwiftUI part here, so expect a few compile errors to fix. They should be small: type mismatches or an API renamed in a newer SDK. Fix them yourself, or paste them to me. Warnings about Sendable or concurrency are fine; the package uses the Swift 5 language mode on purpose.
4. **Run on a real iPad** with a front camera; this is the real test. The Simulator has no camera, so there it only shows practice mode (do check that practice mode works too). For **My Mac (Designed for iPad)**, check that the camera starts and the preview isn't sideways.
5. **The camera prompt** should show the text from `Package.swift` (`.camera(purposeString:)`). Deny it once and check that the lesson still finishes in practice mode.
6. **Hand tracking.** The green dots should sit on your hands in the mirrored preview, and the "2 hands" badge should light up in the warm-up. If the dots are mirrored the wrong way, change the `1 - p.x` in `App/CameraPreview.swift`.
7. **Do the signs pass?** This is the biggest unknown. The model was trained on MediaPipe landmarks and this app feeds it Apple Vision landmarks: no depth (z = 0), and 16 of the 33 body joints filled in from nearby points (6 of those come from the hand tracking). Sign HELLO, NAME and WHAT a few times each, in good light, with your head, shoulders and hands in frame.
   - If correct signs keep failing, first flip `rightHandGoesInFirstSlot` in `Core/PoseMapping.swift` and try again. Which hand goes in which slot is the most likely mismatch.
   - If they still fail, lower `greatMinProb`, `passMinProb` and `passRankedMinProb` a little in `Core/SignCheck.swift`.
   - Check that a wrong sign (wave randomly) still fails.
8. **Time lesson 1 from a cold start;** it must fit in 3 minutes. Then check rotation, light and Dark Mode (both are supported), VoiceOver on the path and the lesson buttons, Reduce Motion (no confetti), and Return/Esc on a Mac keyboard.
9. **Airplane mode:** run the whole lesson offline.
10. **Submit:**
    1. Quit Xcode.
    2. Delete any `.swiftpm/` or `xcuserdata` folders inside `SignSpeak.swiftpm`.
    3. Right-click `SignSpeak.swiftpm` → Compress, which gives about 3 MB, well under 500 MB.
    4. Re-open the zip on another Mac or iPad if you can.
    5. Check Apple's current rules page for the exact Xcode / Swift Playgrounds versions they'll judge with.

## Be upfront about AI help

The challenge allows AI tools if you disclose them, and requires the work to be yours. Most of this Swift code was written by an AI assistant (Claude) from your web app's design, model and course. Say so plainly in the submission form, and make the project yours before you submit: understand every file, tune it on your own device, and make the changes you'd want. Judges also read your written answers. For example:

> I trained the ASL sign model and designed SignSpeak's lessons. I used Claude (Anthropic) to help port the web app to Swift, including the BiLSTM inference code and the Vision landmark mapping, then tested and tuned it on my iPad.

Only say what's true. Edit it to match what you did.

## Re-making the model file or test data

From the repo root:

```bash
python3 swift/tools/export_weights.py
node --experimental-strip-types --no-warnings --import ./scripts/src-alias.mjs swift/tools/make-fixtures.ts
cd swift && swift run -c release core-checks
```

- `export_weights.py` (needs `onnx`, `onnxruntime`, `numpy`) writes `bilstm200.bin` and `labels.json`, then checks a numpy forward pass against onnxruntime.
- `make-fixtures.ts` runs the web pipeline to make `Checks/fixtures.json`.

## Optional: Core ML instead

On your Mac you can convert the checkpoint with `pip install torch coremltools` and `coremltools.convert` on a traced `torch.jit` model of `models/asl-citizen-bilstm200/asl_citizen_bilstm200_rl.pt`. The input is `features` with shape (1, 200, 450), float32. Then call it from `SignModel.probabilities`. Compare it against `core-checks` before switching. This path hasn't been tried, and the pure-Swift model already runs on device without it.
