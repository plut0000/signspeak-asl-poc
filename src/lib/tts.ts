export function speechSupported() {
  return typeof window !== "undefined" && "speechSynthesis" in window;
}

export function pickEnglishVoice() {
  if (!speechSupported()) return null;
  const voices = window.speechSynthesis.getVoices();
  return (
    voices.find(
      (voice) =>
        voice.lang.toLowerCase().startsWith("en") &&
        /google|samantha|daniel|natural|premium|enhanced/i.test(voice.name),
    ) ??
    voices.find((voice) => voice.lang.toLowerCase().startsWith("en-us")) ??
    voices.find((voice) => voice.lang.toLowerCase().startsWith("en")) ??
    null
  );
}

let unlocked = false;

/**
 * iPadOS and Safari only let a page speak after speech has started inside a
 * tap. The translation arrives after an async upload, outside that tap, so it
 * would be dropped silently. Call this from the Start signing tap: a silent
 * utterance unlocks speech for the rest of the page's life.
 */
export function unlockSpeech() {
  if (unlocked || !speechSupported()) return;
  unlocked = true;
  try {
    const primer = new SpeechSynthesisUtterance(" ");
    primer.volume = 0;
    primer.rate = 2;
    window.speechSynthesis.speak(primer);
    window.speechSynthesis.resume();
  } catch {
    unlocked = false;
  }
}

export function speakEnglish(text: string) {
  if (!speechSupported()) {
    throw new Error("This browser does not support text-to-speech.");
  }

  const utterance = new SpeechSynthesisUtterance(text);
  utterance.lang = "en-US";
  utterance.rate = 0.95;
  utterance.pitch = 1;
  const voice = pickEnglishVoice();
  if (voice) utterance.voice = voice;

  window.speechSynthesis.cancel();
  window.speechSynthesis.speak(utterance);
  // Safari can leave the queue paused after cancel(); nudge it.
  window.speechSynthesis.resume();
  return utterance;
}

/** cancel() fires these on the utterance it stops; they are not failures. */
export function isBenignSpeechError(error: string | undefined) {
  return error === "interrupted" || error === "canceled";
}

export function stopSpeaking() {
  if (speechSupported()) {
    window.speechSynthesis.cancel();
  }
}
