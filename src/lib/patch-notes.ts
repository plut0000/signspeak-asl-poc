export const DEMO_VERSION = "3.2.0";

export const PATCH_NOTES = {
  version: DEMO_VERSION,
  title: "What's new in v3.2",
  summary:
    "SignSpeak now runs as an app on iPad and Mac, speaks reliably on Safari, and is easier to use when you are signing on your own. The model and routing did not change.",
  highlights: [
    "An iPad app (it also runs on Apple silicon Macs) wraps the same studio. Safari can also install SignSpeak with Add to Home Screen on iPad or Add to Dock on any Mac.",
    "Speech is unlocked when you tap Start signing, so iPad and Safari read the English aloud instead of staying silent. Cancelled speech no longer shows an error.",
    "A 3-second countdown (on by default) gives you time to get your hands in frame. On a Mac, Space starts and stops signing.",
    "This session lists every translation so far, each with its own replay button.",
    "If iPadOS turns the camera off, for example when you switch apps, it comes back when you return. The screen stays awake while the camera is on.",
  ],
} as const;
