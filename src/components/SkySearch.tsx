import { useEffect, useImperativeHandle, useLayoutEffect, useMemo, useRef, useState, type KeyboardEvent, type ReactNode, type Ref } from 'react';
import { createPortal } from 'react-dom';
import type { MediaType, Title } from '../types';
import { GENRES, GENRE_COLORS, ORDER } from '../lib/catalog';
import { search } from '../lib/search';
import { useStore } from '../lib/store';
import { useNav } from '../nav';
import { AddTitle } from './AddTitle';
import { ChevronLeft, ChevronRight, PlusIcon, SearchIcon, XIcon } from './Icons';
import { Sheet } from './Sheet';

const TYPES: { value: MediaType; label: string }[] = [{ value: 'movie', label: 'Movies' }, { value: 'tv', label: 'Shows' }];
const NEAR = 4; // cards drawn either side of the one in the middle; the rest are empty slots
const FLY_AFTER = 260; // wait for a pause in typing before flying to the best match
const calm = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

export interface SearchHandle {
  /** Clears the search and puts the bar back to rest. */
  close(): void;
  /** Puts the keyboard away. */
  blur(): void;
  /** Brings a title's card to the middle, if it's one of the results. */
  show(i: number): boolean;
}

/**
 * The Galaxy's search, at the bottom of the map in thumb's reach. Results are a row of cards just
 * above the bar: swipe them (or use the arrows) and the map flies from one title to the next, tied
 * to your finger. Chips above narrow by type and genre, or browse with nothing typed.
 */
export function SkySearch({ ref, active, focusKey, covered, card, onResults, onLand, onScrub }: {
  ref: Ref<SearchHandle>;
  active: boolean;
  /** Changes when another screen sends you here to search. */
  focusKey: number;
  /** Another card is up, so the results step aside until it closes. */
  covered: boolean;
  /** A title's card, the same one a tap on the map opens. */
  card: (t: Title) => ReactNode;
  /** The results' places on the map, best first. */
  onResults: (ids: number[]) => void;
  /** The title now in the middle; `jump` when the map should fly there by itself. */
  onLand: (i: number | null, jump: boolean) => void;
  /** Swiping: `k` of the way from title `a` to title `b`. */
  onScrub: (a: number, b: number, k: number) => void;
}) {
  const { data } = useStore();
  const nav = useNav();
  const [open, setOpen] = useState(false);
  const [q, setQ] = useState('');
  const [type, setType] = useState<MediaType | null>(null);
  const [genres, setGenres] = useState<string[]>([]);
  const [at, setAt] = useState(0);
  const [adding, setAdding] = useState(false);
  const input = useRef<HTMLInputElement>(null);
  const deck = useRef<HTMLDivElement>(null);
  /** Where the row was last put or seen, in cards, so only real movement moves the map. */
  const pos = useRef(0);
  /** The card the arrows are on their way to, so quick taps add up. */
  const heading = useRef<number | null>(null);
  const landed = useRef<number | null>(null);
  const takeoff = useRef(0);

  const typed = q.trim();
  const asking = open && (!!typed || !!type || genres.length > 0);
  const results = useMemo(
    () => (asking ? search(q, { type: type ?? undefined, genres }) : []),
    // Titles you add join the catalog, so search again when one is added.
    [asking, q, type, genres, data.custom.length],
  );
  const ids = useMemo(() => results.map((t) => ORDER.get(t.id)!), [results]);

  const reset = (to = 0) => {
    pos.current = to;
    heading.current = null;
    setAt(to);
  };
  /** How far apart cards are, in pixels. */
  const pitch = () => {
    const [a, b] = deck.current?.children ?? [];
    return a && b ? (b as HTMLElement).offsetLeft - (a as HTMLElement).offsetLeft : 0;
  };

  // New results: back to the first card, and once typing pauses, fly to it.
  useLayoutEffect(() => {
    reset();
    if (deck.current) deck.current.scrollLeft = 0;
    onResults(ids);
    if (!ids.length) {
      landed.current = null;
      onLand(null, false);
      return;
    }
    if (landed.current === ids[0]) return onLand(ids[0], false);
    takeoff.current = window.setTimeout(() => {
      landed.current = ids[0];
      onLand(ids[0], true);
    }, FLY_AFTER);
    return () => clearTimeout(takeoff.current);
  }, [ids]);

  // Hidden rows lose their place in some browsers: put it back when they return.
  useLayoutEffect(() => {
    if (!covered && active && deck.current) deck.current.scrollLeft = pos.current * pitch();
  }, [covered, active]);

  useEffect(() => {
    if (!focusKey) return;
    setOpen(true);
    input.current?.focus();
  }, [focusKey]);

  const close = () => {
    setQ('');
    setType(null);
    setGenres([]);
    setOpen(false);
    input.current?.blur();
  };

  useImperativeHandle(ref, () => ({
    close,
    blur() {
      input.current?.blur();
      if (!asking) setOpen(false);
    },
    show(i) {
      const k = ids.indexOf(i);
      if (k < 0) return false;
      reset(k);
      landed.current = i;
      if (deck.current) deck.current.scrollLeft = k * pitch();
      onLand(i, true);
      return true;
    },
  }));

  const scrolled = () => {
    const w = pitch();
    if (!w || !ids.length) return;
    // The last slot (adding a title) isn't on the map: the view waits at the last result.
    const p = Math.max(0, Math.min(ids.length - 1, deck.current!.scrollLeft / w));
    if (Math.abs(p - pos.current) < 0.004) return;
    pos.current = p;
    clearTimeout(takeoff.current);
    const a = Math.floor(p);
    onScrub(ids[a], ids[Math.min(ids.length - 1, a + 1)], p - a);
    const mid = Math.round(p);
    if (mid !== at) {
      setAt(mid);
      landed.current = ids[mid];
      onLand(ids[mid], false);
    }
  };

  const step = (d: number) => {
    const from = heading.current ?? at;
    const to = Math.max(0, Math.min(ids.length - 1, from + d));
    heading.current = to;
    deck.current?.scrollTo({ left: to * pitch(), behavior: calm() ? 'auto' : 'smooth' });
  };

  const keys = (e: KeyboardEvent) => {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      step(e.key === 'ArrowDown' ? 1 : -1);
    } else if (e.key === 'Enter') input.current?.blur();
    else if (e.key === 'Escape') close();
  };

  // Tapping a chip or arrow mustn't take the keyboard away.
  const keep = (e: { preventDefault(): void }) => e.preventDefault();
  const clear = () => {
    if (!asking) return close();
    setQ('');
    setType(null);
    setGenres([]);
    input.current?.focus();
  };
  const toggleGenre = (g: string) => setGenres((gs) => (gs.includes(g) ? gs.filter((x) => x !== g) : [...gs, g]));

  return (
    <div className={`sky-search ${open ? 'open' : ''}`} role="search">
      {asking && (
        <div className="deck" ref={deck} hidden={covered} onScroll={scrolled} onPointerDown={() => { heading.current = null; }}>
          {results.map((t, k) => (
            <div key={t.id} className={`deck-slot ${k === at ? 'mid' : ''}`} inert={k !== at}>
              {Math.abs(k - at) <= NEAR && card(t)}
            </div>
          ))}
          <div className={`deck-slot ${results.length ? '' : 'mid'}`}>
            {typed ? (
              <button className="deck-add" onClick={() => setAdding(true)}>
                <PlusIcon size={16} />
                <span>{results.length ? 'Can’t find it?' : 'No matches.'} <b>Add “{typed}”</b></span>
              </button>
            ) : <p className="deck-add">{results.length ? 'That’s the best known of them.' : 'Nothing matches.'}</p>}
          </div>
        </div>
      )}
      {open && (
        <div className="deck-chips" onMouseDown={keep}>
          {TYPES.map((o) => (
            <button key={o.value} className={`chip toggle any ${type === o.value ? 'on' : ''}`} aria-pressed={type === o.value}
              onClick={() => setType(type === o.value ? null : o.value)}>{o.label}</button>
          ))}
          <i aria-hidden="true" />
          {GENRES.map((g) => (
            <button key={g} className={`chip toggle ${genres.includes(g) ? 'on' : ''}`} style={{ ['--c' as string]: GENRE_COLORS[g] }}
              aria-pressed={genres.includes(g)} onClick={() => toggleGenre(g)}>{g}</button>
          ))}
        </div>
      )}
      <div className="search-bar">
        <label className="search-field">
          <SearchIcon size={17} />
          <input ref={input} type="search" placeholder="Fly to a movie, show, director…" aria-label="Search" value={q}
            onChange={(e) => { setQ(e.target.value); setOpen(true); }} onFocus={() => setOpen(true)} onKeyDown={keys}
            enterKeyHint="search" autoCorrect="off" autoCapitalize="off" spellCheck={false} />
          {ids.length > 0 && <span className="deck-count" aria-live="polite">{at + 1}/{ids.length}</span>}
          {open && (
            <button type="button" className="clear-btn" onMouseDown={keep} onClick={clear} aria-label={asking ? 'Clear search' : 'Close search'}>
              <XIcon size={12} strokeWidth={3} />
            </button>
          )}
        </label>
        {ids.length > 1 && !covered && (
          <div className="deck-step" role="group" aria-label="Results" onMouseDown={keep}>
            <button onClick={() => step(-1)} disabled={at === 0} aria-label="Previous result"><ChevronLeft size={19} strokeWidth={2.4} /></button>
            <button onClick={() => step(1)} disabled={at === ids.length - 1} aria-label="Next result"><ChevronRight size={19} strokeWidth={2.4} /></button>
          </div>
        )}
      </div>
      {createPortal(<Sheet open={adding} onClose={() => setAdding(false)} z={55} label="Add a title">
        {adding && (
          <AddTitle initial={q} type={type ?? undefined} onClose={() => setAdding(false)}
            onDone={(id, added) => {
              setAdding(false);
              if (added) nav.notify('Added to Teli');
              nav.openDetail(id);
            }} />
        )}
      </Sheet>, document.body)}
    </div>
  );
}
