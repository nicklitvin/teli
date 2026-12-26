import { useEffect, useImperativeHandle, useLayoutEffect, useMemo, useRef, type KeyboardEvent, type ReactNode, type Ref, useState } from 'react';
import { ORDER } from '../lib/catalog';
import type { Rec } from '../lib/recommend';
import { cardAt, isAd, slotOf } from '../lib/ads';
import { count } from '../lib/track';
import { AdCard } from './AdCard';
import { SearchIcon, XIcon } from './Icons';

const NEAR = 4; // cards drawn either side of the one in the middle; the rest are empty slots
const FLY_AFTER = 260; // wait for a pause in typing before flying to the first card
const OPENING = 1000; // how long the whole galaxy shows before the first flight
const calm = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

export interface DockHandle {
  /** Puts the keyboard away and leaves the map where it is. */
  blur(): void;
  /** Brings a title's card to the middle, if it has one. */
  show(i: number): boolean;
}

/**
 * The bottom of the Galaxy, in thumb's reach: a row of title cards (your picks, or what you
 * searched for), then one row with the search field and `tools`. Swipe the cards and the map
 * flies from one title to the next, tied to your finger; tap the edge of the next card to step.
 */
export function SkyDock({ ref, active, covered, query, onQuery, placeholder, items, dealKey, ads, card, end, tools, onLand, onScrub }: {
  ref: Ref<DockHandle>;
  active: boolean;
  /** Another card is up, so the row steps aside until it closes. */
  covered: boolean;
  query: string;
  onQuery: (q: string) => void;
  placeholder: string;
  items: Rec[];
  /** Changes when `items` is a different set (not just one card fewer), so the row starts over. */
  dealKey: string;
  /** Put an ad after every few cards. */
  ads: boolean;
  card: (r: Rec) => ReactNode;
  /** The last card, after everything. */
  end: ReactNode;
  /** Buttons beside the search field. */
  tools: ReactNode;
  /** The card now in the middle; `jump` when the map should fly there by itself. */
  onLand: (k: number | null, jump: boolean) => void;
  /** Swiping: `k` of the way from title `a` to title `b`, by their places on the map. */
  onScrub: (a: number, b: number, k: number) => void;
}) {
  const [at, setAt] = useState(0);
  /** The slot in the middle: `at`'s, or the ad's after it. */
  const [mid, setMid] = useState(0);
  const slot = (k: number) => (ads ? slotOf(k) : k);
  const slots = slot(items.length);
  useEffect(() => { if (ads && isAd(mid)) count('ads_seen'); }, [ads, mid]);
  const input = useRef<HTMLInputElement>(null);
  const deck = useRef<HTMLDivElement>(null);
  /** Where the row was last put or seen, in cards, so only real movement moves the map. */
  const pos = useRef(0);
  /** The card the arrow keys are on their way to, so quick presses add up. */
  const heading = useRef<number | null>(null);
  const landed = useRef<number | null>(null);
  const takeoff = useRef(0);
  const opened = useRef(false);
  const lastKey = useRef<string | null>(null);
  /** How far you'd got in each set, to come back to after a search. */
  const left = useRef(new Map<string, number>());
  const busy = useRef(covered);
  busy.current = covered;

  const ids = useMemo(() => items.map((r) => ORDER.get(r.title.id)!), [items]);
  /** How far apart cards are, in pixels. */
  const pitch = () => {
    const [a, b] = deck.current?.children ?? [];
    return a && b ? (b as HTMLElement).offsetLeft - (a as HTMLElement).offsetLeft : 0;
  };
  const put = (k: number) => {
    pos.current = k;
    heading.current = null;
    left.current.set(dealKey, k);
    setAt(k);
    setMid(slot(k));
    if (deck.current) deck.current.scrollLeft = slot(k) * pitch();
  };

  // A different set starts over (or picks up where you left it); a card leaving this one lets the
  // next slide in. Either way the map flies to whatever is now in the middle.
  useLayoutEffect(() => {
    const fresh = lastKey.current !== dealKey;
    lastKey.current = dealKey;
    const k = Math.max(0, Math.min(ids.length - 1, fresh ? left.current.get(dealKey) ?? 0 : Math.round(pos.current)));
    put(k);
    if (!ids.length) {
      landed.current = null;
      return onLand(null, false);
    }
    onLand(k, false);
    if (landed.current === ids[k]) return;
    takeoff.current = window.setTimeout(() => {
      opened.current = true;
      if (busy.current) return;
      landed.current = ids[k];
      onLand(k, true);
    }, opened.current ? (fresh ? FLY_AFTER : 0) : OPENING);
    return () => clearTimeout(takeoff.current);
  }, [ids, dealKey]);

  // Hidden rows lose their place in some browsers: put it back when they return.
  useLayoutEffect(() => {
    if (!covered && active && deck.current) deck.current.scrollLeft = slot(Math.round(pos.current)) * pitch();
    setMid(slot(Math.round(pos.current)));
    // Ads arriving move the cards along, too.
  }, [covered, active, ads]);

  useImperativeHandle(ref, () => ({
    blur() {
      input.current?.blur();
      clearTimeout(takeoff.current);
      opened.current = true;
    },
    show(i) {
      const k = ids.indexOf(i);
      if (k < 0) return false;
      put(k);
      landed.current = i;
      onLand(k, true);
      return true;
    },
  }));

  const scrolled = () => {
    const w = pitch();
    if (!w || !ids.length) return;
    const s = Math.max(0, Math.min(slots, deck.current!.scrollLeft / w));
    setMid(Math.round(s));
    // Ads and the last slot aren't titles: the view waits at the one before.
    const p = Math.min(ids.length - 1, ads ? cardAt(s) : s);
    if (Math.abs(p - pos.current) < 0.004) return;
    pos.current = p;
    clearTimeout(takeoff.current);
    opened.current = true;
    const a = Math.floor(p);
    onScrub(ids[a], ids[Math.min(ids.length - 1, a + 1)], p - a);
    const k = Math.round(p);
    if (k !== at) {
      count('cards_swiped');
      setAt(k);
      left.current.set(dealKey, k);
      landed.current = ids[k];
      onLand(k, false);
    }
  };

  const scrollTo = (s: number) => deck.current?.scrollTo({ left: s * pitch(), behavior: calm() ? 'auto' : 'smooth' });
  const stepTo = (k: number) => {
    heading.current = Math.max(0, Math.min(ids.length, k));
    scrollTo(slot(heading.current));
  };

  const keys = (e: KeyboardEvent) => {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      stepTo((heading.current ?? at) + (e.key === 'ArrowDown' ? 1 : -1));
    } else if (e.key === 'Enter') input.current?.blur();
    else if (e.key === 'Escape') {
      onQuery('');
      input.current?.blur();
    }
  };

  return (
    <>
      <div className="deck" ref={deck} hidden={covered} onScroll={scrolled} onPointerDown={() => { heading.current = null; }}>
        {Array.from({ length: slots }, (_, s) => {
          const ad = ads && isAd(s);
          const r = items[ads ? cardAt(s) : s];
          return (
            <div key={ad ? `ad${s}` : r.title.id} className={`deck-slot ${s === mid ? 'mid' : ''}`} onClick={s === mid ? undefined : () => scrollTo(s)}>
              {ad ? <div inert={s !== mid}><AdCard near={Math.abs(s - mid) <= 1} /></div>
                : Math.abs(s - mid) <= NEAR && <div inert={s !== mid}>{card(r)}</div>}
            </div>
          );
        })}
        <div className="deck-slot mid">{end}</div>
      </div>
      <div className="search-bar" role="search">
        <label className="search-field">
          <SearchIcon size={18} />
          <input ref={input} type="search" placeholder={placeholder} aria-label="Search movies, shows, directors" value={query}
            onChange={(e) => onQuery(e.target.value)} onKeyDown={keys}
            enterKeyHint="search" autoCorrect="off" autoCapitalize="off" spellCheck={false} />
          {query.trim() && items.length > 0 && <span className="deck-count" aria-live="polite">{at + 1}/{items.length}</span>}
          {query && (
            <button type="button" className="clear-btn" onMouseDown={(e) => e.preventDefault()} onClick={() => onQuery('')} aria-label="Clear search">
              <XIcon size={12} strokeWidth={3} />
            </button>
          )}
        </label>
        {tools}
      </div>
    </>
  );
}
