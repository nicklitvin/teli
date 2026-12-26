import { useEffect, useMemo, useRef, useState, type PointerEvent as ReactPointerEvent, type RefObject } from 'react';
import type { Rating } from '../types';
import { CATALOG, ORDER, imageSrc } from '../lib/catalog';
import { flight, type Path, type View } from '../lib/flight';
import { EXTENT, HOODS, sky, type Hood } from '../lib/skymap';
import { count, track } from '../lib/track';
import { ZoomIcon } from './Icons';

/** Where to point the view: a spot and how much of the map around it to show. `key` makes a repeat request fly again. */
export interface FlyTo { x: number; y: number; w: number; h: number; key: number }
/**
 * Moves the map. `drag` zooms by a factor right away about the middle of what you can see, `step`
 * glides there, `tap` zooms in or, once fully in, back out to the whole map; `scrub` puts the view `k` of the way along the flight from one title to another.
 */
export interface Zoomer { drag(f: number): void; done(): void; step(f: number): void; tap(): void; home(): void; scrub(a: number, b: number, k: number): void }

const VERDICT_COLOR = { good: '#2fd393', ok: '#f8b940', bad: '#fb6b8a', dnf: '#9aa0c8' };
const LINK = 0.045; // constellation lines longer than this (in map units) aren't drawn
const NONE: string[] = [];
const MAX_ZOOM = 140;
const FULL = 100; // this far in, a tap on the zoom button goes back out
const REACH = 16; // how far from a dot (in screen pixels) a tap still counts as on it
const MAX_TITLES = 30; // title names on screen at once
const MAX_POSTERS = 18; // names with a poster beside them take more room
const THUMB = { w: 22, h: 33 };

/** Small posters for names on the map, loaded as they're first needed; `onLoad` redraws once each arrives. */
const thumbs = new Map<string, HTMLImageElement | null>();
function thumb(i: number, onLoad: () => void): HTMLImageElement | null {
  const t = CATALOG[i];
  if (!t.image) return null;
  const got = thumbs.get(t.id);
  if (got !== undefined) return got?.complete && got.naturalWidth ? got : null;
  const img = new Image();
  img.decoding = 'async';
  img.onload = onLoad;
  img.onerror = () => thumbs.set(t.id, null);
  img.src = imageSrc(t.image, 120);
  thumbs.set(t.id, img);
  return null;
}
const CHASE_MS = 60; // how closely the view trails a swipe through the cards; hides uneven scroll steps
const CATCH_UP_MS = 240; // and when the swipe starts with the view somewhere else, so it doesn't lurch
const TITLE_SPAN = 0.03; // how much of the map to show around a title flown to
const FADE_MS = 260; // how long a new name takes to fade in

/** Which titles the map shows: everything, only what you've rated, or only what you haven't. */
const reduceMotion = () => typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches;

/**
 * Your ratings joined into constellations: a minimum spanning tree over your rated titles'
 * spots, keeping only the short links, so nearby favourites connect and far-apart ones don't.
 */
function constellations(ids: number[]): [number, number][] {
  const n = ids.length;
  if (n < 2) return [];
  const inTree = new Uint8Array(n);
  const best = new Float64Array(n).fill(Infinity);
  const from = new Int32Array(n).fill(-1);
  const edges: [number, number][] = [];
  best[0] = 0;
  for (let k = 0; k < n; k++) {
    let u = -1;
    for (let i = 0; i < n; i++) if (!inTree[i] && (u < 0 || best[i] < best[u])) u = i;
    inTree[u] = 1;
    if (from[u] >= 0 && best[u] <= LINK) edges.push([ids[from[u]], ids[u]]);
    const ux = sky.x[ids[u]];
    const uy = sky.y[ids[u]];
    for (let i = 0; i < n; i++) {
      if (inTree[i]) continue;
      const d = Math.hypot(sky.x[ids[i]] - ux, sky.y[ids[i]] - uy);
      if (d < best[i]) { best[i] = d; from[i] = u; }
    }
  }
  return edges;
}

const FONT = '"Inter Variable", system-ui, sans-serif';

/** A label's box on screen: x, y, width, height. */
type Box = [number, number, number, number];
const NO_BOX: Box = [0, 0, 0, 0];
/** A title you can tap: its dot and its name's box. */
interface Target { i: number; x: number; y: number; box: Box }

/** A rounded rectangle path (canvas roundRect where there is one). */
function pill(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, radius = h / 2) {
  ctx.beginPath();
  if (ctx.roundRect) ctx.roundRect(x, y, w, h, radius);
  else ctx.rect(x, y, w, h);
}

/**
 * The whole library as a sky of dots, coloured by neighbourhood, with your rated titles as bright
 * stars joined into constellations and your watchlist as rings. Drag to pan, pinch or scroll to
 * zoom. Neighbourhood names show when zoomed out, titles when zoomed in, and only named things can
 * be tapped: a title's name (or its dot) picks it, a neighbourhood's name picks its genre. With `names`
 * off, your own stars and watchlist rings are what you can tap. `own` leaves
 * just the titles you've rated, or just the ones you've saved.
 */
export function SkyMap({ ratings, seen, watch, highlight, selected, onPick, onHood, fly, size, bottom = 0, own = null, onFull, names = true, posters = false, picked = NONE, pins = null, zoom }: {
  /** The ratings drawn as stars (already narrowed by any rating filters). */
  ratings: Map<string, Rating>;
  /** Every title you've rated, by map index. */
  seen: Set<number>;
  watch: Set<string>;
  /** Only these titles stay bright; the rest fade back. */
  highlight: Set<number> | null;
  selected: number | null;
  onPick: (i: number | null) => void;
  fly: FlyTo | null;
  /** Changes when the catalog grows, so new dots get drawn. */
  size: number;
  /** Pixels at the bottom covered by a card: labels stay out of it and flights centre above it. */
  bottom?: number;
  own?: 'watched' | 'saved' | null;
  /** Called when the map gets as close in as a tap on the zoom button goes, and when it leaves. */
  onFull?: (full: boolean) => void;
  names?: boolean;
  /** A small poster beside each title's name (so fewer names fit). */
  posters?: boolean;
  /** A tap on a neighbourhood's name. */
  onHood?: (h: Hood) => void;
  /** The genres picked in the filters, whose names are outlined. */
  picked?: string[];
  /** Titles with a card in the row (your picks or search results), marked on the map. */
  pins?: number[] | null;
  /** Filled in with ways to move the map, for the zoom control and search. */
  zoom?: RefObject<Zoomer | null>;
}) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const cam = useRef({ x: 0.5, y: 0.5, s: 0, fit: 0, w: 0, h: 0, dpr: 1 });
  const frame = useRef(0);
  const anim = useRef(0);
  /** Where a swipe through search results wants the view; it trails just behind. */
  const goal = useRef<View | null>(null);
  const lag = useRef(CHASE_MS);
  /** The hop being swiped through, drawn as a trail between the two titles. */
  const hop = useRef<{ a: number; b: number; k: number } | null>(null);
  const route = useRef<{ key: string; path: Path } | null>(null);

  // Dots grouped by neighbourhood, so each colour is set once per frame.
  const byHood = useMemo(() => {
    const m = new Map<number, number[]>();
    for (let i = 0; i < size; i++) {
      let a = m.get(sky.c[i]);
      if (!a) m.set(sky.c[i], (a = []));
      a.push(i);
    }
    return HOODS.map((h) => ({ h, ids: m.get(h.id) ?? [] }));
  }, [size]);

  const rated = useMemo(
    () => (own === 'saved' ? [] : [...ratings.values()].map((r) => ({ i: ORDER.get(r.id)!, r })).filter((x) => x.i !== undefined && x.i < size)),
    [ratings, size, own],
  );
  const links = useMemo(() => constellations(rated.map((x) => x.i)), [rated]);
  const watched = useMemo(
    () => (own === 'watched' ? [] : [...watch].map((id) => ORDER.get(id)).filter((i): i is number => i !== undefined && i < size)),
    [watch, size, own],
  );

  // Everything the draw call reads, kept in a ref so pointer handlers and animation see the latest.
  const state = useRef({ byHood, rated, links, watched, highlight, selected, bottom, own, seen, names, posters, picked, pins });
  state.current = { byHood, rated, links, watched, highlight, selected, bottom, own, seen, names, posters, picked, pins };
  // What the last frame drew a name for, in screen pixels: these are all a tap can land on.
  // Names on screen and when each appeared, so they keep their place as you move (instead of
  // reshuffling every frame) and new ones fade in. While you're dragging, pinching, scrolling or
  // flying, only names already showing are drawn; new ones wait until the map settles.
  const labels = useRef({ titles: new Map<number, number>(), hoods: new Map<number, number>() });
  const moving = useRef(false);
  const settle = useRef(0);
  const targets = useRef<{ titles: Target[]; hoods: { h: Hood; box: Box }[] }>({ titles: [], hoods: [] });

  const full = useRef(false);
  const draw = () => {
    const near = cam.current.fit > 0 && cam.current.s >= cam.current.fit * FULL;
    if (near !== full.current) {
      full.current = near;
      onFull?.(near);
    }
    const el = canvas.current;
    const c = cam.current;
    if (!el || !c.w || !c.s) return;
    const ctx = el.getContext('2d')!;
    const { byHood, rated, links, watched, highlight, selected, bottom, own, seen, names, posters, picked, pins } = state.current;
    const hit: typeof targets.current = { titles: [], hoods: [] };
    targets.current = hit;
    const now = performance.now();
    const was = labels.current;
    const next = { titles: new Map<number, number>(), hoods: new Map<number, number>() };
    labels.current = next;
    let fading = false;
    /** How far a name has faded in, noting it as showing this frame; null if it can't appear yet. */
    const appear = (memo: Map<number, number>, into: Map<number, number>, id: number) => {
      const since = memo.get(id) ?? (moving.current ? null : now);
      if (since === null) return null;
      into.set(id, since);
      const k = Math.min(1, (now - since) / FADE_MS);
      if (k < 1) fading = true;
      return k;
    };
    ctx.setTransform(c.dpr, 0, 0, c.dpr, 0, 0);
    ctx.clearRect(0, 0, c.w, c.h);
    const sx = (x: number) => (x - c.x) * c.s + c.w / 2;
    const sy = (y: number) => (y - c.y) * c.s + c.h / 2;
    const zoom = c.s / c.fit;
    const N = CATALOG.length;

    const grow = Math.min(2.2, zoom ** 0.35);
    // Nebulae: a soft glow of each neighbourhood's colour, so the sky reads as regions.
    ctx.globalCompositeOperation = 'lighter';
    for (const { h } of byHood) {
      for (const p of h.parts) {
        const r = Math.sqrt(p.n) * 0.0042 * c.s;
        const g = ctx.createRadialGradient(sx(p.x), sy(p.y), 0, sx(p.x), sy(p.y), r);
        g.addColorStop(0, `${h.color}26`);
        g.addColorStop(1, `${h.color}00`);
        ctx.fillStyle = g;
        ctx.fillRect(sx(p.x) - r, sy(p.y) - r, r * 2, r * 2);
      }
    }
    ctx.globalCompositeOperation = 'source-over';

    // Dots: well-known titles a little bigger, everything grows a bit as you zoom in. Showing only
    // what you've seen or saved leaves the dots out (your stars and rings are drawn below).
    for (const { h, ids } of own ? [] : byHood) {
      ctx.fillStyle = h.color;
      for (const pass of highlight ? [0, 1] : [1]) {
        ctx.beginPath();
        ctx.globalAlpha = highlight ? (pass ? 0.95 : 0.08) : 0.55;
        for (const i of ids) {
          if (highlight && highlight.has(i) !== !!pass) continue;
          const x = sx(sky.x[i]);
          const y = sy(sky.y[i]);
          if (x < -4 || y < -4 || x > c.w + 4 || y > c.h + 4) continue;
          const pop = 1 - i / N;
          const r = (0.45 + 1.3 * pop * pop * pop) * grow * (highlight && pass ? 1.25 : 1);
          // Tiny dots as squares (cheap, and they look the same); bigger ones round.
          if (r < 1.1) ctx.fillRect(x - r, y - r, r * 2, r * 2);
          else {
            ctx.moveTo(x + r, y);
            ctx.arc(x, y, r, 0, Math.PI * 2);
          }
        }
        ctx.fill();
        ctx.beginPath();
      }
    }
    ctx.globalAlpha = 1;

    // Constellations, then your stars on top.
    ctx.strokeStyle = 'rgba(220, 225, 255, 0.32)';
    ctx.lineWidth = 1;
    ctx.beginPath();
    for (const [a, b] of links) {
      ctx.moveTo(sx(sky.x[a]), sy(sky.y[a]));
      ctx.lineTo(sx(sky.x[b]), sy(sky.y[b]));
    }
    ctx.stroke();

    ctx.strokeStyle = 'rgba(167, 155, 255, 0.85)';
    ctx.lineWidth = 1.3;
    for (const i of watched) {
      const x = sx(sky.x[i]);
      const y = sy(sky.y[i]);
      if (x < -10 || y < -10 || x > c.w + 10 || y > c.h + 10) continue;
      ctx.globalAlpha = highlight && !highlight.has(i) ? 0.25 : 1;
      ctx.beginPath();
      ctx.arc(x, y, 3.6 + grow * 0.6, 0, Math.PI * 2);
      ctx.stroke();
    }
    ctx.globalAlpha = 1;

    for (const { i, r } of rated) {
      const x = sx(sky.x[i]);
      const y = sy(sky.y[i]);
      if (x < -12 || y < -12 || x > c.w + 12 || y > c.h + 12) continue;
      const big = r.verdict === 'good' ? 1.25 : r.verdict === 'ok' ? 1 : 0.8;
      ctx.globalAlpha = (r.verdict === 'bad' || r.verdict === 'dnf' ? 0.7 : 1) * (highlight && !highlight.has(i) ? 0.22 : 1);
      ctx.fillStyle = `${VERDICT_COLOR[r.verdict]}40`;
      ctx.beginPath();
      ctx.arc(x, y, (5 + grow) * big, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = VERDICT_COLOR[r.verdict];
      ctx.beginPath();
      ctx.arc(x, y, (1.8 + grow * 0.45) * big, 0, Math.PI * 2);
      ctx.fill();
      if (r.verdict === 'good') {
        ctx.fillStyle = '#fff';
        ctx.beginPath();
        ctx.arc(x, y, 1.1 * big, 0, Math.PI * 2);
        ctx.fill();
      }
    }
    ctx.globalAlpha = 1;

    // Titles in the row of cards, and the trail of the hop between two of them.
    if (pins) {
      for (const i of pins) {
        const x = sx(sky.x[i]);
        const y = sy(sky.y[i]);
        if (x < -12 || y < -12 || x > c.w + 12 || y > c.h + 12) continue;
        ctx.fillStyle = 'rgba(62, 230, 212, 0.22)';
        ctx.beginPath();
        ctx.arc(x, y, 6 + grow, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = '#d9fffa';
        ctx.beginPath();
        ctx.arc(x, y, 1.8 + grow * 0.4, 0, Math.PI * 2);
        ctx.fill();
      }
      const h = hop.current;
      if (h && h.a !== h.b && h.a < sky.n && h.b < sky.n) {
        const [ax, ay, bx, by] = [sx(sky.x[h.a]), sy(sky.y[h.a]), sx(sky.x[h.b]), sy(sky.y[h.b])];
        const g = ctx.createLinearGradient(ax, ay, bx, by);
        g.addColorStop(0, '#8b7bff');
        g.addColorStop(1, '#3ee6d4');
        ctx.globalAlpha = Math.sin(Math.PI * h.k) * 0.9;
        ctx.strokeStyle = g;
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.moveTo(ax, ay);
        ctx.quadraticCurveTo((ax + bx) / 2 + (by - ay) * 0.14, (ay + by) / 2 - (bx - ax) * 0.14, bx, by);
        ctx.stroke();
        ctx.globalAlpha = 1;
      }
    }

    // The tapped title: a ring, whatever else is showing.
    if (selected !== null && selected < sky.n) {
      ctx.strokeStyle = '#fff';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(sx(sky.x[selected]), sy(sky.y[selected]), 9 + grow, 0, Math.PI * 2);
      ctx.stroke();
    }
    if (!names) {
      labels.current = { titles: new Map(), hoods: new Map() };
      // No names to tap, so your own stars and watchlist rings are the targets.
      for (const i of [...rated.map((x) => x.i), ...watched]) hit.titles.push({ i, x: sx(sky.x[i]), y: sy(sky.y[i]), box: NO_BOX });
      return;
    }

    // Labels in screen space, skipping any that would overlap one already placed. Each sits on a
    // dark pill or halo so it reads over bright patches.
    const boxes: Box[] = [];
    const fits = (x: number, y: number, w: number, h: number) => {
      if (x < 4 || y < 44 || x + w > c.w - 4 || y + h > c.h - 4 - bottom) return false;
      if (boxes.some(([bx, by, bw, bh]) => x < bx + bw && x + w > bx && y < by + bh && y + h > by)) return false;
      boxes.push([x, y, w, h]);
      return true;
    };
    ctx.textBaseline = 'middle';
    ctx.lineJoin = 'round';
    if (selected !== null && selected < sky.n) {
      const x = sx(sky.x[selected]);
      const y = sy(sky.y[selected]);
      ctx.font = `650 13.5px ${FONT}`;
      const text = CATALOG[selected].title;
      const w = ctx.measureText(text).width + 18;
      boxes.push([x - w / 2, y - 34, w, 24]);
      hit.titles.push({ i: selected, x, y, box: [x - w / 2, y - 34, w, 24] });
      ctx.fillStyle = 'rgba(5, 6, 16, 0.88)';
      pill(ctx, x - w / 2, y - 34, w, 24);
      ctx.fill();
      ctx.fillStyle = '#fff';
      ctx.textAlign = 'center';
      ctx.fillText(text, x, y - 21.5);
    }
    // Neighbourhood names: on the biggest patch of each, fading out as titles take over.
    const hoodAlpha = Math.max(0, Math.min(1, (5 - zoom) / 2.5));
    if (hoodAlpha > 0) {
      ctx.font = `650 12px ${FONT}`;
      // Names already showing keep their spot; then the biggest neighbourhoods.
      const order = [...byHood].sort((a, b) => Number(was.hoods.has(b.h.id)) - Number(was.hoods.has(a.h.id)) || b.h.n - a.h.n);
      for (const { h } of order) {
        const text = h.label;
        const w = ctx.measureText(text).width + 30;
        const x = sx(h.x);
        const y = sy(h.y);
        if (!was.hoods.has(h.id) && moving.current) continue;
        if (!fits(x - w / 2, y - 12, w, 24)) continue;
        const k = appear(was.hoods, next.hoods, h.id) ?? 0;
        if (hoodAlpha * k > 0.4) hit.hoods.push({ h, box: [x - w / 2, y - 12, w, 24] });
        ctx.globalAlpha = hoodAlpha * k * (highlight && !picked.includes(h.label) ? 0.6 : 1);
        ctx.fillStyle = picked.includes(h.label) ? 'rgba(10, 12, 30, 0.95)' : 'rgba(5, 6, 16, 0.78)';
        pill(ctx, x - w / 2, y - 12, w, 24);
        ctx.fill();
        if (picked.includes(h.label)) {
          ctx.strokeStyle = h.color;
          ctx.lineWidth = 1.5;
          ctx.stroke();
        }
        ctx.fillStyle = h.color;
        ctx.beginPath();
        ctx.arc(x - w / 2 + 12, y, 3.5, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = '#f4f3ff';
        ctx.textAlign = 'left';
        ctx.fillText(text, x - w / 2 + 21, y + 0.5);
      }
      ctx.globalAlpha = 1;
    }
    // Zoomed in: titles, your stars first (highlighted ones before the rest), then the best known.
    // Showing only what you've seen or saved, those are named at any zoom.
    const onlyMine = !!own;
    const ringed = new Set(own === 'saved' ? watched : []);
    if (zoom > 3 || (onlyMine && rated.length + ringed.size)) {
      const titleAlpha = onlyMine ? 1 : Math.min(1, (zoom - 3) / 2);
      ctx.textAlign = 'left';
      // Order: your highlighted stars, your other stars, names already showing, then the best known.
      const picks: [number, number][] = [];
      const queued = new Set<number>();
      const queue = (i: number, rank: number) => {
        if (!queued.has(i)) { queued.add(i); picks.push([i, rank]); }
      };
      for (const i of pins ?? []) queue(i, -4e9);
      for (const { i } of rated) queue(i, highlight && !highlight.has(i) ? -2e9 : -3e9);
      for (const i of ringed) queue(i, highlight && !highlight.has(i) ? -2e9 : -3e9);
      for (const i of was.titles.keys()) {
        if (i >= sky.n || (highlight && !highlight.has(i))) continue;
        if (own && !(own === 'saved' ? ringed : seen).has(i)) continue;
        queue(i, -1e9 + i);
      }
      if (!onlyMine) {
        // Visible dots, best known first (catalog order is popularity order).
        const x0 = c.x - c.w / 2 / c.s;
        const x1 = c.x + c.w / 2 / c.s;
        const y0 = c.y - c.h / 2 / c.s;
        const y1 = c.y + c.h / 2 / c.s;
        for (let i = 0; i < sky.n && picks.length < 600; i++) {
          if (sky.x[i] < x0 || sky.x[i] > x1 || sky.y[i] < y0 || sky.y[i] > y1) continue;
          if (highlight && !highlight.has(i)) continue;
          queue(i, i);
        }
      }
      picks.sort((a, b) => a[1] - b[1]);
      let placed = 0;
      const ratedSet = new Set(rated.map((x) => x.i));
      // With posters, each name has a small poster between it and its dot.
      const pw = posters ? THUMB.w + 6 : 0;
      const ph = posters ? THUMB.h : 16;
      for (const [i] of picks) {
        if (placed >= (posters ? MAX_POSTERS : MAX_TITLES) || i === selected) continue;
        if (moving.current && !was.titles.has(i)) continue;
        const mine = ratedSet.has(i) || ringed.has(i);
        ctx.font = `${mine ? 650 : 550} 12px ${FONT}`;
        const text = CATALOG[i].title.length > 26 ? `${CATALOG[i].title.slice(0, 25)}…` : CATALOG[i].title;
        const w = ctx.measureText(text).width;
        const x = sx(sky.x[i]) + 8;
        const y = sy(sky.y[i]);
        const box: Box = [x - 2, y - ph / 2, pw + w + 4, ph];
        if (!fits(...box)) continue;
        const k = appear(was.titles, next.titles, i) ?? 0;
        if (titleAlpha * k > 0.4) hit.titles.push({ i, x: x - 8, y, box });
        ctx.globalAlpha = titleAlpha * k * (mine ? 1 : 0.85) * (highlight && !highlight.has(i) ? 0.5 : 1);
        if (posters) {
          const top = y - THUMB.h / 2;
          ctx.save();
          pill(ctx, x, top, THUMB.w, THUMB.h, 4);
          ctx.fillStyle = `${HOODS.find((h) => h.id === sky.c[i])?.color ?? '#8e8e93'}55`;
          ctx.fill();
          ctx.clip();
          const img = thumb(i, redraw);
          if (img) {
            // Cover the slot: crop the poster to its 2:3 shape from the middle.
            const r = THUMB.w / THUMB.h;
            const iw = img.naturalWidth;
            const ih = img.naturalHeight;
            const [cw, ch] = iw / ih > r ? [ih * r, ih] : [iw, iw / r];
            ctx.drawImage(img, (iw - cw) / 2, (ih - ch) / 2, cw, ch, x, top, THUMB.w, THUMB.h);
          }
          ctx.restore();
          pill(ctx, x, top, THUMB.w, THUMB.h, 4);
          ctx.strokeStyle = mine ? 'rgba(255, 255, 255, 0.85)' : 'rgba(255, 255, 255, 0.22)';
          ctx.lineWidth = 1;
          ctx.stroke();
        }
        ctx.strokeStyle = 'rgba(4, 5, 14, 0.92)';
        ctx.lineWidth = 4;
        ctx.strokeText(text, x + pw, y);
        ctx.fillStyle = mine ? '#ffffff' : '#d6d4f2';
        ctx.fillText(text, x + pw, y);
        placed++;
      }
      ctx.globalAlpha = 1;
    }
    if (fading) redraw();
  };

  /** The map is on the move: hold the names where they are until it's been still a moment. */
  const stir = () => {
    moving.current = true;
    clearTimeout(settle.current);
  };
  const still = (ms = 140) => {
    clearTimeout(settle.current);
    settle.current = window.setTimeout(() => {
      moving.current = false;
      redraw();
    }, ms);
  };

  const redraw = () => {
    cancelAnimationFrame(frame.current);
    frame.current = requestAnimationFrame(draw);
  };

  const clamp = () => {
    const c = cam.current;
    c.s = Math.max(c.fit * 0.8, Math.min(c.fit * MAX_ZOOM, c.s));
    c.x = Math.max(0, Math.min(1, c.x));
    c.y = Math.max(0, Math.min(1, c.y));
  };

  // Size the canvas to its box (and the screen's pixel density); fit the whole sky the first time.
  useEffect(() => {
    const el = canvas.current!;
    const ro = new ResizeObserver(() => {
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height) return;
      const c = cam.current;
      c.dpr = Math.min(2, window.devicePixelRatio || 1);
      c.w = r.width;
      c.h = r.height;
      el.width = Math.round(r.width * c.dpr);
      el.height = Math.round(r.height * c.dpr);
      const fit = Math.min(r.width / (EXTENT.w * 1.08), r.height / (EXTENT.h * 1.08));
      if (!c.s) {
        c.s = fit;
        c.x = EXTENT.x;
        c.y = EXTENT.y;
      } else c.s *= fit / c.fit;
      c.fit = fit;
      draw();
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  useEffect(redraw);

  /** Stops the view wherever it is. */
  const halt = () => {
    cancelAnimationFrame(anim.current);
    goal.current = null;
    hop.current = null;
  };

  /** Flies the view to a spot and zoom, taking longer the farther it is. */
  const glide = (to: View, time?: number) => {
    const c = cam.current;
    const path = flight({ x: c.x, y: c.y, s: c.s }, to, c.w);
    const ms = reduceMotion() ? 0 : time ?? Math.max(420, Math.min(1300, path.length * 260));
    const t0 = performance.now();
    halt();
    if (ms) stir();
    const step = (now: number) => {
      const k = ms ? Math.min(1, (now - t0) / ms) : 1;
      Object.assign(c, path.at(k < 0.5 ? 2 * k * k : 1 - (-2 * k + 2) ** 2 / 2));
      draw();
      if (k < 1) anim.current = requestAnimationFrame(step);
      else if (ms) still(0);
    };
    anim.current = requestAnimationFrame(step);
  };

  /** The view of a spot, zoomed so its area fills most of the part of the screen no card covers. */
  const viewOf = (f: Omit<FlyTo, 'key'>): View => {
    const c = cam.current;
    if (f.w >= 1) return { x: EXTENT.x, y: EXTENT.y, s: c.fit };
    const { bottom } = state.current;
    const fill = Math.min(c.w / Math.max(f.w, 0.004), (c.h - bottom) / Math.max(f.h, 0.004)) * 0.7;
    const s = Math.max(c.fit * 1.5, Math.min(c.fit * 40, fill));
    return { x: f.x, y: f.y + bottom / 2 / s, s };
  };
  const viewOfTitle = (i: number) => viewOf({ x: sky.x[i], y: sky.y[i], w: TITLE_SPAN, h: TITLE_SPAN });

  /** Moves the view a little closer to where the swipe has got to, until it's there. */
  const chase = (last: number) => (now: number) => {
    const c = cam.current;
    const g = goal.current;
    if (!g) return;
    const e = 1 - Math.exp(-Math.max(1, now - last) / lag.current);
    lag.current = Math.max(CHASE_MS, lag.current * 0.97);
    c.x += (g.x - c.x) * e;
    c.y += (g.y - c.y) * e;
    c.s *= (g.s / c.s) ** e;
    if (Math.hypot(g.x - c.x, g.y - c.y) * c.s < 0.4 && Math.abs(Math.log(g.s / c.s)) < 0.002) {
      Object.assign(c, g);
      goal.current = null;
      still(90);
      draw();
      return;
    }
    draw();
    anim.current = requestAnimationFrame(chase(now));
  };

  // Fly to a requested spot.
  useEffect(() => {
    if (!fly) return;
    if (!cam.current.fit) return;
    glide(viewOf(fly));
    return halt;
  }, [fly?.key]);

  // ---- Gestures: one finger pans, two pinch, wheel zooms, a tap picks ----
  const pointers = useRef(new Map<number, { x: number; y: number }>());
  const gesture = useRef({ moved: 0, t: 0, dist: 0, pinched: false });

  const zoomAt = (px: number, py: number, factor: number) => {
    const c = cam.current;
    const wx = c.x + (px - c.w / 2) / c.s;
    const wy = c.y + (py - c.h / 2) / c.s;
    c.s *= factor;
    clamp();
    c.x = wx - (px - c.w / 2) / c.s;
    c.y = wy - (py - c.h / 2) / c.s;
    clamp();
    redraw();
  };

  const local = (e: ReactPointerEvent | WheelEvent) => {
    const r = canvas.current!.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  };

  const down = (e: ReactPointerEvent) => {
    halt();
    canvas.current!.setPointerCapture(e.pointerId);
    pointers.current.set(e.pointerId, local(e));
    if (pointers.current.size === 1) gesture.current = { moved: 0, t: performance.now(), dist: 0, pinched: false };
    if (pointers.current.size === 2) {
      const [a, b] = [...pointers.current.values()];
      gesture.current.dist = Math.hypot(a.x - b.x, a.y - b.y);
      gesture.current.moved = 99;
      gesture.current.pinched = true;
    }
  };

  const move = (e: ReactPointerEvent) => {
    const prev = pointers.current.get(e.pointerId);
    if (!prev) return;
    const p = local(e);
    const c = cam.current;
    if (pointers.current.size === 1) {
      gesture.current.moved += Math.abs(p.x - prev.x) + Math.abs(p.y - prev.y);
      if (gesture.current.moved > 8) stir();
      c.x -= (p.x - prev.x) / c.s;
      c.y -= (p.y - prev.y) / c.s;
      clamp();
      pointers.current.set(e.pointerId, p);
      redraw();
      return;
    }
    pointers.current.set(e.pointerId, p);
    stir();
    const [a, b] = [...pointers.current.values()];
    const dist = Math.hypot(a.x - b.x, a.y - b.y);
    if (gesture.current.dist) zoomAt((a.x + b.x) / 2, (a.y + b.y) / 2, dist / gesture.current.dist);
    gesture.current.dist = dist;
  };

  const up = (e: ReactPointerEvent) => {
    const was = pointers.current.get(e.pointerId);
    pointers.current.delete(e.pointerId);
    if (pointers.current.size === 1) gesture.current.dist = 0;
    if (!pointers.current.size && moving.current) {
      still();
      count(gesture.current.pinched ? 'map_pinches' : 'map_drags');
    }
    if (!was || pointers.current.size || gesture.current.moved > 8 || performance.now() - gesture.current.t > 500) return;
    // A tap only lands on something with a name showing: the title whose dot is within reach (the
    // nearest, if several) or whose name it's on, else the neighbourhood whose name it's on.
    const p = local(e);
    const on = ([x, y, w, h]: Box) => w > 0 && p.x >= x - 6 && p.x <= x + w + 6 && p.y >= y - 6 && p.y <= y + h + 6;
    let pick: number | null = null;
    let best = Infinity;
    for (const t of targets.current.titles) {
      const d = Math.hypot(t.x - p.x, t.y - p.y);
      const score = d <= REACH ? d : on(t.box) ? REACH + 1 : Infinity;
      if (score < best) { best = score; pick = t.i; }
    }
    const hood = pick === null ? targets.current.hoods.find((t) => on(t.box)) : undefined;
    if (hood && onHood) return onHood(hood.h);
    onPick(pick);
  };

  // The zoom control zooms about the middle of the map you can see (above the cards).
  const middle = () => {
    const c = cam.current;
    return { x: c.w / 2, y: (c.h - state.current.bottom) / 2 };
  };
  if (zoom) {
    zoom.current = {
      drag(f) {
        halt();
        stir();
        const m = middle();
        zoomAt(m.x, m.y, f);
      },
      done() { still(); },
      step(f) {
        const c = cam.current;
        if (!c.fit) return;
        const m = middle();
        const wx = c.x + (m.x - c.w / 2) / c.s;
        const wy = c.y + (m.y - c.h / 2) / c.s;
        const s = Math.max(c.fit * 0.8, Math.min(c.fit * MAX_ZOOM, c.s * f));
        const in01 = (v: number) => Math.max(0, Math.min(1, v));
        glide({ x: in01(wx - (m.x - c.w / 2) / s), y: in01(wy - (m.y - c.h / 2) / s), s }, 320);
      },
      tap() {
        const c = cam.current;
        if (!c.fit) return;
        if (c.s < c.fit * FULL) this.step(2);
        else this.home();
      },
      home() {
        if (cam.current.fit) glide({ x: EXTENT.x, y: EXTENT.y, s: cam.current.fit });
      },
      scrub(a, b, k) {
        const c = cam.current;
        if (!c.fit) return;
        if (reduceMotion()) {
          halt();
          Object.assign(c, viewOfTitle(k < 0.5 ? a : b));
          still();
          return redraw();
        }
        const key = [a, b, c.w, c.h, c.fit, state.current.bottom].join();
        if (route.current?.key !== key) route.current = { key, path: flight(viewOfTitle(a), viewOfTitle(b), c.w) };
        const chasing = goal.current !== null;
        goal.current = route.current.path.at(k);
        if (!chasing) {
          cancelAnimationFrame(anim.current);
          const off = Math.hypot(goal.current.x - c.x, goal.current.y - c.y) * c.s + Math.abs(Math.log(goal.current.s / c.s)) * 200;
          lag.current = off > 60 ? CATCH_UP_MS : CHASE_MS;
        }
        hop.current = { a, b, k };
        stir();
        if (!chasing) anim.current = requestAnimationFrame(chase(performance.now()));
      },
    };
  }

  useEffect(() => {
    const el = canvas.current!;
    const wheel = (e: WheelEvent) => {
      e.preventDefault();
      halt();
      stir();
      still(220);
      const p = local(e);
      zoomAt(p.x, p.y, Math.exp(-e.deltaY * (e.ctrlKey ? 0.01 : 0.0022)));
    };
    el.addEventListener('wheel', wheel, { passive: false });
    return () => el.removeEventListener('wheel', wheel);
  }, []);

  return (
    <canvas ref={canvas} className="sky-canvas" role="img" aria-label="Map of every title, with your ratings as constellations"
      onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={up} />
  );
}

/**
 * Zoom without pinching: tap to zoom in (all the way in, a tap goes back out to the whole map), or
 * slide on it: up or right to zoom in, down or left to zoom out. A double tap goes
 * straight back out to the whole map.
 */
export function ZoomControl({ zoom, out }: { zoom: RefObject<Zoomer | null>; out: boolean }) {
  const drag = useRef<{ id: number; x: number; y: number; at: number; moved: boolean } | null>(null);
  // A drag shouldn't also count as a tap.
  const dragged = useRef(false);
  const [on, setOn] = useState(false);
  const tapped = useRef(-Infinity);
  const tap = () => {
    const now = performance.now();
    const twice = now - tapped.current < 300;
    if (twice) zoom.current?.home();
    else zoom.current?.tap();
    track('zoom', { how: twice ? 'double tap' : out ? 'tap out' : 'tap in' });
    tapped.current = now;
  };
  const down = (e: ReactPointerEvent<HTMLButtonElement>) => {
    dragged.current = false;
    drag.current = { id: e.pointerId, x: e.clientX, y: e.clientY, at: 0, moved: false };
    e.currentTarget.setPointerCapture(e.pointerId);
  };
  const move = (e: ReactPointerEvent) => {
    const d = drag.current;
    if (!d || d.id !== e.pointerId) return;
    if (!d.moved) {
      if (Math.hypot(e.clientX - d.x, e.clientY - d.y) < 5) return;
      d.moved = dragged.current = true;
      setOn(true);
    }
    // Up and right both zoom in.
    const at = e.clientX - d.x - (e.clientY - d.y);
    zoom.current?.drag(Math.exp((at - d.at) / 110));
    d.at = at;
  };
  const up = (e: ReactPointerEvent) => {
    const d = drag.current;
    if (!d || d.id !== e.pointerId) return;
    drag.current = null;
    if (d.moved) {
      setOn(false);
      zoom.current?.done();
      track('zoom', { how: 'slide' });
    }
  };
  return (
    <button className={`dock-btn zoom-ctl ${on ? 'on' : ''}`} aria-label={out ? 'Zoom out' : 'Zoom in'}
      onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={up}
      onClick={() => { if (!dragged.current) tap(); }}
      onKeyDown={(e) => {
        if (e.key !== 'ArrowUp' && e.key !== 'ArrowDown') return;
        e.preventDefault();
        zoom.current?.step(e.key === 'ArrowUp' ? 1.8 : 1 / 1.8);
      }}>
      <ZoomIcon out={out} size={21} strokeWidth={2.1} />
    </button>
  );
}
