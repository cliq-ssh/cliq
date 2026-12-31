import { useEffect, useRef } from 'react';

import { COLS, LOGO, ROWS, WORD } from './frames';
import styles from './AsciiLogo.module.css';

const NOISE = '!#$%&*+-=?@^~:;<>/|';
const HOLD_MS = 5000;
const WAVE_MS = 600;
const JITTER_MS = 150;
const SCRAMBLE_MS = 350;
const HOVER_RADIUS = 5;
const HOVER_TICK_MS = 60;

const FRAMES = [LOGO.join(''), WORD.join('')];
const randomChar = () => NOISE[Math.floor(Math.random() * NOISE.length)];

type Morph = { to: number; start: number; delays: number[] };
type Pointer = { col: number; row: number };

function render(cells: string): string {
  let out = '';
  for (let r = 0; r < ROWS; r++) {
    out += cells.slice(r * COLS, (r + 1) * COLS) + (r < ROWS - 1 ? '\n' : '');
  }
  return out;
}

export default function AsciiLogo() {
  const preRef = useRef<HTMLPreElement>(null);
  const artRef = useRef<HTMLSpanElement>(null);

  useEffect(() => {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      return undefined;
    }

    const pre = preRef.current;
    const art = artRef.current;
    if (!pre || !art) return undefined;
    const size = COLS * ROWS;

    let current = 0; // index into FRAMES that is fully shown
    let morph: Morph | null = null; // {to, start, delays}
    let pointer: Pointer | null = null; // {col, row}
    let noise = new Array(size).fill(' ');
    let lastNoise = 0;
    let raf = 0;
    let timer: number | undefined;

    const inRadius = (i: number) => {
      if (!pointer) return false;
      const dc = (i % COLS) - pointer.col;
      const dr = (Math.floor(i / COLS) - pointer.row) * 2;
      return dc * dc + dr * dr <= HOVER_RADIUS * HOVER_RADIUS;
    };

    const draw = (now: number) => {
      raf = 0;
      if (now - lastNoise > HOVER_TICK_MS) {
        noise = noise.map(randomChar);
        lastNoise = now;
      }

      const from = FRAMES[current];
      const to = morph ? FRAMES[morph.to] : from;
      const t = morph ? now - morph.start : 0;
      let cells = '';

      for (let i = 0; i < size; i++) {
        let ch = from[i];
        if (morph && (from[i] !== ' ' || to[i] !== ' ')) {
          const d = morph.delays[i];
          if (t >= d + SCRAMBLE_MS) ch = to[i];
          else if (t >= d) ch = noise[i];
        }
        if (ch !== ' ' && inRadius(i)) ch = noise[i];
        cells += ch;
      }
      art.textContent = render(cells);

      if (morph && t >= WAVE_MS + JITTER_MS + SCRAMBLE_MS) {
        current = morph.to;
        morph = null;
        schedule();
      }
      if (morph || pointer) raf = requestAnimationFrame(draw);
    };

    const kick = () => {
      if (!raf) raf = requestAnimationFrame(draw);
    };

    const startMorph = () => {
      const delays: number[] = new Array(size);
      for (let i = 0; i < size; i++) {
        delays[i] = ((i % COLS) / COLS) * WAVE_MS + Math.random() * JITTER_MS;
      }
      morph = { to: 1 - current, start: performance.now(), delays };
      kick();
    };

    function schedule() {
      clearTimeout(timer);
      if (!document.hidden) timer = window.setTimeout(startMorph, HOLD_MS);
    }

    const onMove = (e: PointerEvent) => {
      const box = pre.getBoundingClientRect();
      const colWidth = art.getBoundingClientRect().width / COLS;
      const rowHeight = parseFloat(getComputedStyle(pre).lineHeight);
      pointer = {
        col: (e.clientX - box.left) / colWidth - 0.5,
        row: (e.clientY - box.top) / rowHeight - 0.5,
      };
      kick();
    };

    const onLeave = () => {
      pointer = null;
      kick();
    };

    const onVisibility = () => {
      if (document.hidden) clearTimeout(timer);
      else if (!morph) schedule();
    };

    pre.addEventListener('pointermove', onMove);
    pre.addEventListener('pointerleave', onLeave);
    pre.addEventListener('pointercancel', onLeave);
    document.addEventListener('visibilitychange', onVisibility);
    schedule();

    return () => {
      clearTimeout(timer);
      cancelAnimationFrame(raf);
      pre.removeEventListener('pointermove', onMove);
      pre.removeEventListener('pointerleave', onLeave);
      pre.removeEventListener('pointercancel', onLeave);
      document.removeEventListener('visibilitychange', onVisibility);
    };
  }, []);

  return (
    <pre ref={preRef} className={styles.logo} aria-hidden="true">
      <span ref={artRef}>{LOGO.join('\n')}</span>
      <span className={styles.cursor} />
    </pre>
  );
}
