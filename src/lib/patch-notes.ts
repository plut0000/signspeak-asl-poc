export const DEMO_VERSION = "4.0.0";

export const PATCH_NOTES = {
  version: DEMO_VERSION,
  title: "What's new in v4.0",
  summary:
    "SignSpeak is now a place to learn ASL. Short lessons teach a few signs at a time, and your camera checks each one as you go. The translator is still here as Free signing.",
  highlights: [
    "Six lessons in three units, from your first hello to short sentences like “Hi! What's your name?”. The first lesson takes about 3 minutes.",
    "Every sign is checked live from hand tracking, with clear feedback: nailed it, close, or what it looked like instead.",
    "Hearts, XP, stars, a daily streak and confetti. Progress stays on your device.",
    "Bad lighting? Skip any sign for free. If the camera can't see your hands, you don't lose a heart.",
  ],
} as const;
