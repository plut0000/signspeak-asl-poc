"use client";

import {
  isBenignSpeechError,
  speakEnglish,
  speechSupported,
  stopSpeaking,
  unlockSpeech,
} from "@/lib/tts";
import { useCallback, useEffect, useRef, useState } from "react";

export function useSpeech() {
  const [speaking, setSpeaking] = useState(false);
  const [error, setError] = useState("");
  const currentRef = useRef<SpeechSynthesisUtterance | null>(null);

  useEffect(() => {
    if (!speechSupported()) return;

    const refresh = () => {
      window.speechSynthesis.getVoices();
    };
    refresh();
    window.speechSynthesis.addEventListener("voiceschanged", refresh);
    return () => {
      window.speechSynthesis.removeEventListener("voiceschanged", refresh);
      stopSpeaking();
    };
  }, []);

  const speak = useCallback((text: string) => {
    if (!text.trim()) return;
    setError("");
    try {
      const utterance = speakEnglish(text);
      currentRef.current = utterance;
      setSpeaking(true);
      // Only the latest utterance owns the speaking flag; a cancelled one
      // must not flip it off (or report an error) after its replacement starts.
      utterance.onend = () => {
        if (currentRef.current === utterance) setSpeaking(false);
      };
      utterance.onerror = (event) => {
        if (currentRef.current !== utterance) return;
        setSpeaking(false);
        if (isBenignSpeechError(event.error)) return;
        setError(
          event.error === "not-allowed"
            ? "Speech was blocked until you tap the page. Tap Replay voice."
            : "The browser could not play speech. Try the Replay button.",
        );
      };
    } catch (caught) {
      setSpeaking(false);
      setError(
        caught instanceof Error
          ? caught.message
          : "Text-to-speech is not available.",
      );
    }
  }, []);

  const stop = useCallback(() => {
    currentRef.current = null;
    stopSpeaking();
    setSpeaking(false);
  }, []);

  return { speaking, error, speak, stop, unlock: unlockSpeech };
}
