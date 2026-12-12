"use client";

import { useEffect, useRef } from "react";

const COLORS = ["#f5a524", "#4fd6e6", "#6fd84a", "#f472b6", "#f1eee6"];

type Piece = {
  x: number;
  y: number;
  vx: number;
  vy: number;
  size: number;
  spin: number;
  angle: number;
  color: string;
  round: boolean;
};

/**
 * A short confetti burst on a full-screen canvas. Change `fire` (any new
 * number) to launch another burst. Skipped for reduced motion.
 */
export function Confetti({ fire, amount = 140 }: { fire: number; amount?: number }) {
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    if (!fire) return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const canvas = canvasRef.current;
    const ctx = canvas?.getContext("2d");
    if (!canvas || !ctx) return;

    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const width = window.innerWidth;
    const height = window.innerHeight;
    canvas.width = width * dpr;
    canvas.height = height * dpr;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const pieces: Piece[] = Array.from({ length: amount }, (_, i) => {
      const fromLeft = i % 2 === 0;
      return {
        x: fromLeft ? width * 0.15 : width * 0.85,
        y: height * 0.75,
        vx: (fromLeft ? 1 : -1) * (3 + Math.random() * 7),
        vy: -(11 + Math.random() * 9),
        size: 6 + Math.random() * 7,
        spin: (Math.random() - 0.5) * 0.4,
        angle: Math.random() * Math.PI,
        color: COLORS[i % COLORS.length],
        round: Math.random() < 0.3,
      };
    });

    let raf = 0;
    const started = performance.now();
    const tick = (now: number) => {
      const t = now - started;
      ctx.clearRect(0, 0, width, height);
      for (const p of pieces) {
        p.vy += 0.38;
        p.vx *= 0.985;
        p.x += p.vx;
        p.y += p.vy;
        p.angle += p.spin;
        ctx.save();
        ctx.globalAlpha = Math.max(0, 1 - Math.max(0, t - 1800) / 700);
        ctx.translate(p.x, p.y);
        ctx.rotate(p.angle);
        ctx.fillStyle = p.color;
        if (p.round) {
          ctx.beginPath();
          ctx.arc(0, 0, p.size / 2, 0, Math.PI * 2);
          ctx.fill();
        } else {
          ctx.fillRect(-p.size / 2, -p.size / 4, p.size, p.size / 2);
        }
        ctx.restore();
      }
      if (t < 2500) raf = requestAnimationFrame(tick);
      else ctx.clearRect(0, 0, width, height);
    };
    raf = requestAnimationFrame(tick);
    return () => {
      cancelAnimationFrame(raf);
      ctx.clearRect(0, 0, width, height);
    };
  }, [fire, amount]);

  return (
    <canvas
      ref={canvasRef}
      aria-hidden="true"
      className="pointer-events-none fixed inset-0 z-[60] h-full w-full"
    />
  );
}
