"use client";

import { cameraErrorMessage } from "@/lib/media";
import { useCallback, useEffect, useRef, useState } from "react";

type CameraStatus = "idle" | "requesting" | "ready" | "denied" | "unsupported";

export function useCamera() {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const [status, setStatus] = useState<CameraStatus>("idle");
  const [error, setError] = useState("");
  /** The user granted the camera at least once on this page. */
  const hadStreamRef = useRef(false);

  const attachStream = useCallback(async (stream: MediaStream) => {
    const video = videoRef.current;
    if (!video) return;
    video.srcObject = stream;
    video.muted = true;
    video.playsInline = true;
    await video.play().catch(() => {
      /* Autoplay can fail until a tap; preview still attaches. */
    });
  }, []);

  const start = useCallback(async () => {
    if (typeof navigator === "undefined" || !navigator.mediaDevices?.getUserMedia) {
      setStatus("unsupported");
      setError("This browser cannot access the camera.");
      return;
    }

    setStatus("requesting");
    setError("");

    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        audio: false,
        video: {
          facingMode: "user",
          width: { ideal: 640 },
          height: { ideal: 480 },
          frameRate: { ideal: 15, max: 24 },
        },
      });
      for (const track of stream.getAudioTracks()) {
        track.stop();
        stream.removeTrack(track);
      }

      streamRef.current?.getTracks().forEach((track) => track.stop());
      streamRef.current = stream;
      for (const track of stream.getVideoTracks()) {
        // iPadOS ends the camera when the app is backgrounded, the cover is
        // closed, or another app takes the camera. Say so instead of
        // leaving a frozen preview.
        track.addEventListener("ended", () => {
          if (streamRef.current !== stream) return;
          streamRef.current = null;
          setStatus("idle");
          setError("The camera turned off. Turn it back on to keep signing.");
        });
      }
      await attachStream(stream);
      hadStreamRef.current = true;
      setStatus("ready");
    } catch (caught) {
      setStatus("denied");
      setError(cameraErrorMessage(caught));
    }
  }, [attachStream]);

  const stop = useCallback(() => {
    streamRef.current?.getTracks().forEach((track) => track.stop());
    streamRef.current = null;
    if (videoRef.current) {
      videoRef.current.srcObject = null;
    }
  }, []);

  useEffect(() => {
    // Coming back to the page: restart a camera the system shut off, and
    // resume a preview Safari paused while the tab or app was hidden.
    const onVisible = () => {
      if (document.visibilityState !== "visible") return;
      const stream = streamRef.current;
      const live = stream?.getVideoTracks().some((t) => t.readyState === "live");
      if (stream && live) {
        void videoRef.current?.play().catch(() => {});
        return;
      }
      if (hadStreamRef.current) void start();
    };
    document.addEventListener("visibilitychange", onVisible);
    return () => document.removeEventListener("visibilitychange", onVisible);
  }, [start]);

  useEffect(() => {
    // Browser cameras must be requested after mount.
    // eslint-disable-next-line react-hooks/set-state-in-effect -- getUserMedia is a mount-time subscription
    void start();
    return () => stop();
  }, [start, stop]);

  return {
    videoRef,
    streamRef,
    status,
    error,
    start,
  };
}
