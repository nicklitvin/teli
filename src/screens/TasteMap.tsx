import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import type { MediaType, Title, Verdict } from '../types';
import { BY_ID, CATALOG, ORDER, metaLine } from '../lib/catalog';
import { NO_FILTER, VERDICTS, countVerdicts, filtering, passes, verdictSummary, type ReviewFilter } from '../lib/rating';
import { useDeal, type Mode } from '../lib/deal';
import { recommend, type Rec } from '../lib/recommend';
import { search } from '../lib/search';
import { HAS_MAP, HOODS, hoodOf, sky, syncSky, type Hood } from '../lib/skymap';
import { useStore } from '../lib/store';
import { UNIVERSE, keysOf, type Dimension } from '../lib/taste';
import { useNav } from '../nav';
import { AddTitle } from '../components/AddTitle';
import { BookmarkIcon, ChevronDown, EyeSlashIcon, FilterIcon, PlanetIcon, PlusIcon, RefreshIcon, UserIcon, XIcon } from '../components/Icons';
import { Poster, VerdictBadge } from '../components/Poster';
import { ReviewFilterGroups } from '../components/ReviewFilters';
import { SkyMap, ZoomControl, type FlyTo, type Show, type Zoomer } from '../components/SkyMap';
import { Sheet } from '../components/Sheet';
import { SkyDock, type DockHandle } from '../components/SkyDock';
import { Screen, Segmented } from '../components/ui';

const MAX_CARDS = 80;
const MODES: { value: Mode; label: string }[] = [{ value: 'picks', label: 'For you' }, { value: 'discover', label: 'Discover' }];
const TYPES: { value: MediaType; label: string }[] = [{ value: 'movie', label: 'Movies' }, { value: 'tv', label: 'Shows' }];
const SHOWS: { value: Show; label: string }[] = [
  { value: 'all', label: 'Both' },
  { value: 'seen', label: 'Seen' },
  { value: 'unseen', label: 'Not seen' },
];

/** How you like the map drawn, remembered on this device. */
function usePref<T extends string>(key: string, initial: T, ok: readonly T[]) {
  const [v, setV] = useState<T>(() => {
    try {
      const s = localStorage.getItem(key) as T | null;
      return s && ok.includes(s) ? s : initial;
    } catch {
      return initial;
    }
  });
  useEffect(() => {
    try {
      localStorage.setItem(key, v);
    } catch { /* private mode: just this visit */ }
  }, [key, v]);
  return [v, setV] as const;
}

/** How many pixels of the bottom of the page the on-screen keyboard covers. */
function useKeyboard(active: boolean) {
  const [px, setPx] = useState(0);
  useEffect(() => {
    const vv = window.visualViewport;
    if (!vv || !active) return;
    const read = () => {
      // Pinch-zooming the page shrinks the viewport too; that isn't a keyboard.
      const hidden = vv.scale > 1.05 ? 0 : window.innerHeight - vv.height;
      const up = hidden > 100;
      // The bar rides above the keyboard, so undo the page scroll iOS does to reveal a field.
      if (up && window.scrollY) window.scrollTo(0, 0);
      setPx(up ? Math.max(0, Math.round(hidden - vv.offsetTop)) : 0);
    };
    read();
    vv.addEventListener('resize', read);
    vv.addEventListener('scroll', read);
    return () => {
      vv.removeEventListener('resize', read);
      vv.removeEventListener('scroll', read);
      setPx(0);
    };
  }, [active]);
  return px;
}

const DIMS: { value: Dimension; label: string }[] = [
  { value: 'genres', label: 'Genres' },
  { value: 'decades', label: 'Decades' },
  { value: 'themes', label: 'Themes' },
  { value: 'makers', label: 'Creators' },
];

/** What's highlighted: any number of picks in each section. */
type Picks = Record<Dimension, string[]>;
const NO_PICKS: Picks = { genres: [], themes: [], decades: [], makers: [] };
const pickList = (p: Picks) => DIMS.flatMap(({ value }) => p[value].map((k) => ({ dim: value, k })));

/** Titles matching the picks: any of a section's picks, and every section that has one. */
function matches(p: Picks, t: Title) {
  return DIMS.every(({ value }) => !p[value].length || keysOf(value, t).some((k) => p[value].includes(k)));
}

/** Your good / ok / bad split in a group, as a small bar. */
function VerdictMix({ n }: { n: Record<Verdict, number> }) {
  return (
    <span className="mix" role="img" aria-label={verdictSummary(n)}>
      {VERDICTS.filter((v) => n[v]).map((v) => <i key={v} className={`v-${v}`} style={{ flexGrow: n[v] }} />)}
    </span>
  );
}

/** What the card at the bottom is showing: a title you tapped or a neighbourhood. */
type Focus = { kind: 'title'; i: number } | { kind: 'hood'; hood: Hood } | null;

/**
 * The galaxy, Teli's home: every title in the library on one map, similar ones together, your
 * ratings lit up as constellations. Your picks sit in a row of cards at the bottom; swipe them and
 * the map flies from one to the next. Under them, one row: search (whose results take the picks'
 * place), filters and zoom. The filters narrow the cards and light up what matches on the map; they
 * also hold Discover, Uncharted (flies you somewhere you've barely been) and how the map is drawn.
 * Only titles and neighbourhoods whose names are showing can be tapped.
 */
export function TasteMap({ active, searchKey, onProfile }: { active: boolean; searchKey: number; onProfile: () => void }) {
  const { data, ratings, toggleWatchlist, toggleDismissed } = useStore();
  const nav = useNav();
  syncSky();
  const [picks, setPicks] = useState<Picks>(NO_PICKS);
  const [type, setType] = useState<MediaType | null>(null);
  const [show, setShow] = useState<Show>('all');
  const [rf, setRf] = useState<ReviewFilter>(NO_FILTER);
  const [filterOpen, setFilterOpen] = useState(false);
  // Filter sections but genres start folded so the panel stays short; one with picks says how many.
  const [unfolded, setUnfolded] = useState<Dimension[]>(['genres']);
  const [focus, setFocus] = useState<Focus>(null);
  const [fly, setFly] = useState<FlyTo | null>(null);
  const zoomer = useRef<Zoomer | null>(null);
  const lastHood = useRef<number | null>(null);
  const finder = useRef<DockHandle>(null);
  /** The title whose card is in the middle of the row. */
  const [hit, setHit] = useState<number | null>(null);
  const [query, setQuery] = useState('');
  const [adding, setAdding] = useState(false);
  const keyboard = useKeyboard(active);
  const [names, setNames] = usePref<'on' | 'off'>('teli:sky-names', 'on', ['on', 'off']);
  const [posters, setPosters] = usePref<'on' | 'off'>('teli:sky-posters', 'off', ['on', 'off']);
  const goTo = (f: Omit<FlyTo, 'key'> | null) => f && setFly({ ...f, key: Date.now() });
  const goToTitle = (i: number) => goTo({ x: sky.x[i], y: sky.y[i], w: 0.03, h: 0.03 });

  // How much of the map the search bar, cards and keyboard cover, so flights land in the clear part.
  const dock = useRef<HTMLDivElement>(null);
  const [cover, setCover] = useState(0);
  useLayoutEffect(() => {
    const el = dock.current;
    if (!el || !active) return;
    const measure = () => {
      const page = el.closest('.screen')!.getBoundingClientRect();
      if (page.height) setCover(Math.round(page.bottom - el.getBoundingClientRect().top));
    };
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, [active, keyboard]);
  // The keyboard came or went while looking at a result: bring it back to the middle, unless it
  // went because you touched the map to move it yourself.
  const touched = useRef(0);
  useEffect(() => {
    if (hit === null || focus || performance.now() - touched.current < 1000) return;
    const t = setTimeout(() => goToTitle(hit), 80);
    return () => clearTimeout(t);
  }, [keyboard]);

  const shownRatings = useMemo(
    () => (filtering(rf) ? new Map([...ratings].filter(([, r]) => passes(r, rf))) : ratings),
    [ratings, rf],
  );
  const seen = useMemo(() => new Set([...ratings.keys()].map((id) => ORDER.get(id)!).filter((i) => i !== undefined)), [ratings]);
  const watch = useMemo(() => new Set(data.watchlist), [data.watchlist]);
  const dismissed = useMemo(() => new Set(data.dismissed), [data.dismissed]);
  const recs = useMemo(() => recommend(ratings, dismissed), [ratings, dismissed]);
  const deal = useDeal(data, ratings, recs);

  // The highlighted titles, by their place on the map.
  const picked = pickList(picks);
  const looking = picked.length > 0 || !!type;
  const narrowed = filtering(rf) && show !== 'unseen';
  const filterCount = picked.length + (type ? 1 : 0) + (show !== 'all' ? 1 : 0) + (narrowed ? rf.verdicts.length + (rf.again ? 1 : 0) : 0);
  const filtered = filterCount > 0;
  const highlight = useMemo(() => {
    if (!pickList(picks).length && !type) return null;
    const s = new Set<number>();
    for (let i = 0; i < sky.n; i++) if ((!type || CATALOG[i].type === type) && matches(picks, CATALOG[i])) s.add(i);
    return s;
  }, [picks, type]);

  /** Adds or removes a pick. */
  const togglePick = (dim: Dimension, k: string) => {
    setPicks({ ...picks, [dim]: picks[dim].includes(k) ? picks[dim].filter((x) => x !== k) : [...picks[dim], k] });
    setFocus(null);
  };

  // The row of cards: what you searched for; your ratings, when only they're showing; or your
  // picks. The filters narrow all of them, and with few picks left, the best known that match follow.
  const { feed } = deal;
  const typed = query.trim();
  const items = useMemo<Rec[]>(() => {
    const fits = (t: Title) => (!type || t.type === type) && matches(picks, t);
    const mine = (t: Title) => {
      const r = ratings.get(t.id);
      return r ? show !== 'unseen' && passes(r, rf) : show !== 'seen' && !narrowed;
    };
    const asRec = (title: Title): Rec => ({ title, score: 0 });
    if (typed) {
      const found = search(typed, { type: type ?? undefined }, filtered ? CATALOG.length : MAX_CARDS);
      return (filtered ? found.filter((t) => fits(t) && mine(t)) : found).slice(0, MAX_CARDS).map(asRec);
    }
    if (show === 'seen' || narrowed) {
      return [...ratings.values()].filter((r) => passes(r, rf)).sort((a, b) => b.at - a.at)
        .map((r) => BY_ID.get(r.id)!).filter((t) => t && fits(t)).slice(0, MAX_CARDS).map(asRec);
    }
    const out = feed.filter((r) => fits(r.title)).slice(0, MAX_CARDS);
    if (looking) {
      const have = new Set(out.map((r) => r.title.id));
      for (const t of CATALOG) {
        if (out.length >= MAX_CARDS) break;
        if (fits(t) && !have.has(t.id) && !ratings.has(t.id) && !dismissed.has(t.id) && !watch.has(t.id)) out.push(asRec(t));
      }
    }
    return out;
    // Titles you add join the catalog, so search again when one is added.
  }, [typed, type, picks, show, rf, ratings, feed, dismissed, watch, data.custom.length]);
  const pins = useMemo(() => items.map((r) => ORDER.get(r.title.id)!), [items]);
  const dealKey = JSON.stringify([typed, type, picks, show, rf, typed ? '' : deal.key]);

  // Somewhere new: a neighbourhood you've barely rated in, weighted by how many of your
  // recommendations live there. With nothing rated yet, the bigger neighbourhoods.
  const uncharted = () => {
    const ratedIn = new Map<number, number>();
    for (const id of ratings.keys()) {
      const h = hoodOf(ORDER.get(id)!);
      if (h) ratedIn.set(h.id, (ratedIn.get(h.id) ?? 0) + 1);
    }
    const pull = new Map<number, number>();
    recs.slice(0, 400).forEach((r, rank) => {
      const h = hoodOf(ORDER.get(r.title.id)!);
      if (h) pull.set(h.id, (pull.get(h.id) ?? 0) + 1 / (1 + rank / 40));
    });
    const scored = HOODS.filter((h) => h.id !== lastHood.current)
      .map((h) => ({ h, s: (ratings.size ? pull.get(h.id) ?? 0.05 : Math.sqrt(h.n)) / (1 + (ratedIn.get(h.id) ?? 0) * 1.5) }))
      .sort((a, b) => b.s - a.s)
      .slice(0, 6);
    const total = scored.reduce((a, b) => a + b.s, 0);
    let r = Math.random() * total;
    const hood = (scored.find((x) => (r -= x.s) <= 0) ?? scored[0])?.h;
    if (!hood) return;
    lastHood.current = hood.id;
    openHood(hood);
  };

  /** Opens a neighbourhood's card and flies to its biggest patch, close enough in to read titles. */
  const openHood = (hood: Hood) => {
    setQuery('');
    setFilterOpen(false);
    setFocus({ kind: 'hood', hood });
    const p = hood.parts[0];
    const span = Math.min(0.12, Math.max(0.03, p.r * 2.2));
    goTo({ x: p.x, y: p.y, w: span, h: span });
  };

  /** Titles to try in a group: your recommendations there first, then its best-known titles you haven't rated. */
  const suggest = (inGroup: (t: Title, i: number) => boolean): Title[] => {
    const fromRecs = recs.filter((r) => inGroup(r.title, ORDER.get(r.title.id)!)).slice(0, 10).map((r) => r.title);
    const seen = new Set(fromRecs.map((t) => t.id));
    const out = [...fromRecs];
    for (let i = 0; i < sky.n && out.length < 12; i++) {
      const t = CATALOG[i];
      if (!seen.has(t.id) && !ratings.has(t.id) && !dismissed.has(t.id) && inGroup(t, i)) out.push(t);
    }
    return out;
  };

  const clearAll = () => {
    setRf(NO_FILTER);
    setPicks(NO_PICKS);
    setType(null);
    setShow('all');
  };
  // How many titles the map shows with these filters: yours that pass the rating filters, the rest
  // unless showing only what you've seen, and only highlighted ones when anything is picked.
  const shownCount = useMemo(() => {
    if (!filterOpen) return 0;
    const mine = new Set([...shownRatings.keys()].map((id) => ORDER.get(id)));
    let n = 0;
    for (let i = 0; i < sky.n; i++) {
      if (highlight && !highlight.has(i)) continue;
      if (seen.has(i) ? show !== 'unseen' && mine.has(i) : show !== 'seen') n++;
    }
    return n;
  }, [filterOpen, shownRatings, highlight, seen, show]);

  // The card: a tapped title wins, then a neighbourhood. Highlighting only changes the map.
  /** A title's card: in the row, or (with a way to close it) from a tap on the map. */
  const titleCard = ({ title: t, because, frontier, close }: Rec, onClose?: () => void) => {
    const r = ratings.get(t.id);
    const saved = watch.has(t.id);
    const hood = hoodOf(ORDER.get(t.id)!);
    // In your picks, saving or hiding a card takes it out of the row, so say so and offer a way back.
    const inPicks = !typed && !onClose;
    const why = frontier?.length ? `New to you: ${frontier.join(', ')}${close ? ', but close to things you love' : ''}`
      : because ? `Because you liked ${because.title}`
        : inPicks && deal.starting ? 'Seen it? Rate it to get your first picks' : null;
    return (
      <div className="sky-card title-card" key={t.id}>
        <button className="sky-card-main" onClick={() => nav.openDetail(t.id)} aria-label={`${t.title}: details`}>
          <Poster t={t} size="md" />
        </button>
        <div className="title-card-side">
          <button className="sky-card-text" onClick={() => nav.openDetail(t.id)}>
            <strong>{t.title}</strong>
            <small>{metaLine(t)}</small>
            {why ? <small className="sky-why">{why}</small>
              : hood && <small className="sky-hood" style={{ ['--c' as string]: hood.color }}><i />{hood.label}</small>}
          </button>
          <div className="sky-card-actions">
            {r ? <VerdictBadge rating={r} size="md" /> : (
              <>
                <button className="rate-btn" onClick={() => nav.openRate(t.id)}>Rate</button>
                <button className={`icon-btn glass ${saved ? 'on' : ''}`} aria-label={saved ? 'Remove from watchlist' : 'Save to watchlist'} aria-pressed={saved}
                  onClick={() => {
                    toggleWatchlist(t.id);
                    if (inPicks && !saved) nav.notify(`Saved ${t.title} to your watchlist`, () => toggleWatchlist(t.id));
                  }}>
                  <BookmarkIcon size={16} filled={saved} />
                </button>
                {inPicks && (
                  <button className="icon-btn glass" aria-label="Not interested"
                    onClick={() => {
                      toggleDismissed(t.id);
                      nav.notify(`Hid ${t.title}`, () => toggleDismissed(t.id));
                    }}>
                    <EyeSlashIcon size={16} />
                  </button>
                )}
              </>
            )}
          </div>
        </div>
        {onClose && <button className="icon-btn ghost card-close" onClick={onClose} aria-label="Close"><XIcon size={14} /></button>}
      </div>
    );
  };
  // After the last card: add what you searched for, or start over.
  const end = typed ? (
    <button className="deck-add" onClick={() => setAdding(true)}>
      <PlusIcon size={16} />
      <span>{items.length ? 'Can’t find it?' : 'No matches.'} <b>Add “{typed}”</b></span>
    </button>
  ) : !items.length && filtered ? (
    <button className="deck-add" onClick={clearAll}><span>Nothing matches. <b>Clear filters</b></span></button>
  ) : (
    <button className="deck-add" onClick={() => deal.fresh()}><RefreshIcon size={16} /><b>Fresh picks</b></button>
  );
  let card = null;
  if (focus?.kind === 'title') {
    card = titleCard({ title: CATALOG[focus.i], score: 0 }, () => setFocus(null));
  } else if (focus?.kind === 'hood') {
    const hood = focus.hood;
    const inGroup = (_: Title, i: number | undefined) => i !== undefined && i < sky.n && sky.c[i] === hood.id;
    const mine = [...ratings.values()].filter((r) => inGroup(BY_ID.get(r.id)!, ORDER.get(r.id)));
    const n = countVerdicts(mine);
    const picks = suggest(inGroup);
    card = (
      <div className="sky-card group-card" key={`h${hood.id}`} style={{ ['--c' as string]: hood.color }}>
        <div className="group-head">
          <span className="swatch" />
          <div>
            <strong>{hood.label}</strong>
            <small>{hood.n.toLocaleString()} titles · {mine.length ? `you've rated ${mine.length}` : 'uncharted for you'}</small>
          </div>
          {mine.length > 0 && <VerdictMix n={n} />}
          <button className="icon-btn ghost" onClick={() => setFocus(null)} aria-label="Close"><XIcon size={14} /></button>
        </div>
        {picks.length > 0 && (
          <div className="sky-shelf">
            {picks.map((t) => (
              <button key={t.id} className="sky-pick" onClick={() => { setFocus({ kind: 'title', i: ORDER.get(t.id)! }); goToTitle(ORDER.get(t.id)!); }}>
                <Poster t={t} size="sm" />
                <span>{t.title}</span>
              </button>
            ))}
          </div>
        )}
      </div>
    );
  }

  return (
    <Screen title="Galaxy" active={active} className="sky">
      {HAS_MAP ? (
        <div className="sky-stage" onPointerDownCapture={(e) => {
          touched.current = performance.now();
          // The first tap only puts the filters away; a flight they started carries on.
          if (filterOpen) {
            e.stopPropagation();
            return setFilterOpen(false);
          }
          finder.current?.blur();
        }}>
        <SkyMap ratings={shownRatings} seen={seen} watch={watch} highlight={highlight} size={sky.n}
          selected={focus?.kind === 'title' ? focus.i : focus ? null : hit} pins={pins.length ? pins : null} fly={fly} bottom={cover}
          show={show} names={names === 'on'} posters={posters === 'on'} focusHood={focus?.kind === 'hood' ? focus.hood.id : null}
          onHood={(h) => setFocus({ kind: 'hood', hood: h })} zoom={zoomer}
          onPick={(i) => {
            // A title in the row comes up there; anything else gets its own card.
            if (i !== null && finder.current?.show(i)) return;
            setFocus(i === null ? (focus?.kind === 'hood' ? focus : null) : { kind: 'title', i });
          }} />
        </div>
      ) : (
        <p className="theater-empty">The map needs rebuilding: run <code>npm run map</code>.</p>
      )}

      <button className="profile-btn" onClick={onProfile} aria-label="Profile"><UserIcon size={20} /></button>

      {filterOpen && (
        <div className="sky-panel filter-panel" role="dialog" aria-label="Filters">
          <div className="filter-head">
            <p className="filter-title">Filters</p>
            {filtered && <button className="filter-clear" onClick={clearAll}>Clear all</button>}
          </div>
          <p className="filter-count" aria-live="polite">
            <b>{shownCount.toLocaleString()}</b> {shownCount === sky.n ? 'titles: everything' : `of ${sky.n.toLocaleString()} titles shown`}
          </p>
          <div className="filter-group" role="group" aria-label="Picks">
            <p className="filter-label">Picks</p>
            <Segmented<Mode> value={deal.mode} options={MODES} onChange={(m) => { if (m !== deal.mode) deal.fresh(m); setFocus(null); }} />
            <div className="look-row">
              <button className="chip toggle any" onClick={uncharted}><PlanetIcon size={14} /> Uncharted</button>
              <button className="chip toggle any" onClick={() => { deal.fresh(); setFilterOpen(false); }}><RefreshIcon size={14} /> Fresh picks</button>
            </div>
            <p className="filter-hint">{deal.mode === 'discover' ? 'Well-known titles from genres and themes new to you.' : 'Chosen from what you’ve rated.'} Uncharted flies you somewhere you’ve barely been.</p>
          </div>
          <div className="filter-group" role="group" aria-label="Type">
            <p className="filter-label">Type</p>
            <div className="genre-wrap">
              {TYPES.map((o) => (
                <button key={o.value} className={`chip toggle any ${type === o.value ? 'on' : ''}`} aria-pressed={type === o.value}
                  onClick={() => { setType(type === o.value ? null : o.value); setFocus(null); }}>{o.label}</button>
              ))}
            </div>
          </div>
          {DIMS.map(({ value, label }) => {
            const open = unfolded.includes(value);
            const n = picks[value].length;
            return (
              <div key={value} className="filter-group" role="group" aria-label={label}>
                <button className={`filter-label filter-fold ${open ? 'open' : ''}`} aria-expanded={open}
                  onClick={() => setUnfolded(open ? unfolded.filter((d) => d !== value) : [...unfolded, value])}>
                  <span>{label}{n > 1 && open ? ' · any of these' : ''}</span>
                  {n > 0 && <b className="fold-count">{n}</b>}
                  <ChevronDown size={16} />
                </button>
                {open && (
                  <div className={`genre-wrap ${UNIVERSE[value].length > 24 ? 'chip-scroll' : ''}`}>
                    {UNIVERSE[value].map((k) => {
                      const on = picks[value].includes(k);
                      return <button key={k} className={`chip toggle any ${on ? 'on' : ''}`} onClick={() => togglePick(value, k)} aria-pressed={on}>{k}</button>;
                    })}
                  </div>
                )}
              </div>
            );
          })}
          {new Set(picked.map((p) => p.dim)).size > 1 && <p className="filter-hint">Showing titles that match every section you picked from.</p>}
          <div className="filter-group" role="group" aria-label="Show">
            <p className="filter-label">Show</p>
            <Segmented<Show> value={show} options={SHOWS} onChange={(v) => { setShow(v); setFocus(null); }} />
          </div>
          {show !== 'unseen' && <ReviewFilterGroups value={rf} onChange={setRf} />}
          <div className="filter-group" role="group" aria-label="On the map">
            <p className="filter-label">On the map</p>
            <div className="genre-wrap">
              <button className={`chip toggle any ${names === 'on' ? 'on' : ''}`} onClick={() => setNames(names === 'on' ? 'off' : 'on')}
                aria-pressed={names === 'on'}>Names</button>
              <button className={`chip toggle any ${posters === 'on' && names === 'on' ? 'on' : ''}`} disabled={names === 'off'}
                onClick={() => setPosters(posters === 'on' ? 'off' : 'on')} aria-pressed={posters === 'on' && names === 'on'}>Posters</button>
            </div>
          </div>
        </div>
      )}

      <div className="sky-bottom" style={keyboard ? { bottom: keyboard + 8 } : undefined}>
        <div className="sky-dock" ref={dock}>
          {card}
          <SkyDock ref={finder} active={active} focusKey={searchKey} covered={!!focus} query={query} items={items} dealKey={dealKey}
            card={(r) => titleCard(r)} end={end}
            onQuery={(q) => {
              setQuery(q);
              setFocus(null);
              setFilterOpen(false);
            }}
            onLand={(k, jump) => {
              setHit(k === null ? null : pins[k]);
              if (k === null) return;
              if (!typed) deal.reached(items.slice(0, k + 1).map((r) => r.title.id));
              if (!jump) return;
              setFocus(null);
              goToTitle(pins[k]);
            }}
            onScrub={(a, b, k) => zoomer.current?.scrub(a, b, k)}
            tools={(
              <>
                <button className={`dock-btn ${filterOpen || filtered ? 'on' : ''}`} onClick={() => setFilterOpen((v) => !v)}
                  aria-expanded={filterOpen} aria-label={filterCount ? `Filters, ${filterCount} on` : 'Filters'}>
                  <FilterIcon size={19} />
                  {filterCount > 0 && <b>{filterCount}</b>}
                </button>
                {HAS_MAP && <ZoomControl zoom={zoomer} />}
              </>
            )} />
        </div>
      </div>
      {createPortal(
        <Sheet open={adding} onClose={() => setAdding(false)} z={55} label="Add a title">
          {adding && (
            <AddTitle initial={typed} type={type ?? undefined} onClose={() => setAdding(false)}
              onDone={(id, added) => {
                setAdding(false);
                if (added) nav.notify('Added to Teli');
                nav.openDetail(id);
              }} />
          )}
        </Sheet>, document.body)}
    </Screen>
  );
}
