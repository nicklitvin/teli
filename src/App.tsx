import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { DetailSheet } from './components/DetailSheet';
import { Guide } from './components/Guide';
import { RateFlow } from './components/RateFlow';
import { Sheet } from './components/Sheet';
import { WhatsNew } from './components/WhatsNew';
import { pendingIds, ratedCount, useStore } from './lib/store';
import { track, trackVisits } from './lib/track';
import { unseenNotes, type NOTES } from './lib/version';
import { NavCtx, type Nav } from './nav';
import { Settings } from './screens/Settings';
import { TasteMap } from './screens/TasteMap';

export default function App() {
  // Settings, opened over the Galaxy from the row at the bottom.
  const [settings, setSettings] = useState(false);

  // Detail sheets form a stack so "More like this" can drill in and back out.
  const [stack, setStack] = useState<string[]>([]);
  const [detailOpen, setDetailOpen] = useState(false);
  const detailOpenRef = useRef(false);

  const [rate, setRate] = useState<{ ids: string[]; intro?: boolean; key: number } | null>(null);
  const [rateOpen, setRateOpen] = useState(false);
  const [guide, setGuide] = useState(false);
  const [news, setNews] = useState<{ notes: typeof NOTES; open: boolean }>({ notes: [], open: false });
  const [toast, setToast] = useState<{ text: string; undo?: () => void; key: number } | null>(null);

  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => setToast(null), 4500);
    return () => clearTimeout(t);
  }, [toast]);

  const { data } = useStore();
  const dataRef = useRef(data);
  dataRef.current = data;

  const nav = useMemo<Nav>(() => ({
    openDetail(id) {
      setStack((s) => (detailOpenRef.current ? [...s, id] : [id]));
      detailOpenRef.current = true;
      setDetailOpen(true);
    },
    openRate(id) {
      setRate({ ids: [id], key: Date.now() });
      setRateOpen(true);
    },
    openReview(intro) {
      const ids = pendingIds(dataRef.current);
      if (!ids.length) return;
      setRate({ ids, intro, key: Date.now() });
      setRateOpen(true);
    },
    openGuide() {
      setGuide(true);
    },
    notify(text, undo) {
      setToast({ text, undo, key: Date.now() });
    },
  }), []);

  // After an update: what's new. First time here: how Teli works. Anyone with ratings or a watchlist from before the guide knows their way around.
  useEffect(() => {
    const d = dataRef.current;
    let returning = ratedCount(d) + d.watchlist.length + d.dismissed.length > 0;
    try {
      returning ||= !!localStorage.getItem('teli:guided');
    } catch {
      return; // storage unavailable: it would come back on every visit
    }
    const notes = unseenNotes(returning);
    if (returning) {
      if (notes.length) setNews({ notes, open: true });
      return;
    }
    setGuide(true);
    track('guide_open', { from: 'first visit' });
  }, []);
  // How things stand each visit, so settings nobody changes show up too.
  useEffect(() => trackVisits(() => {
    const d = dataRef.current;
    let names = true, posters = false;
    try {
      names = localStorage.getItem('teli:sky-names') !== 'off';
      posters = localStorage.getItem('teli:sky-posters') === 'on';
    } catch {
      /* storage unavailable: the defaults */
    }
    return { names, posters, rated: ratedCount(d), saved: d.watchlist.length, hidden: d.dismissed.length };
  }), []);
  const closeGuide = useCallback(() => {
    setGuide(false);
    try {
      localStorage.setItem('teli:guided', '1');
    } catch {
      /* storage unavailable */
    }
  }, []);

  const closeNews = useCallback(() => setNews((n) => ({ ...n, open: false })), []);

  // Ratings carried over from the old rankings: ask once per visit to go through them again.
  useEffect(() => {
    if (!pendingIds(dataRef.current).length) return;
    try {
      if (sessionStorage.getItem('teli:review-asked')) return;
      sessionStorage.setItem('teli:review-asked', '1');
    } catch {
      /* storage unavailable — ask anyway */
    }
    nav.openReview(true);
  }, [nav]);

  const closeDetail = useCallback(() => {
    detailOpenRef.current = false;
    setDetailOpen(false);
  }, []);
  const closeRate = useCallback(() => setRateOpen(false), []);

  const current = stack[stack.length - 1];

  return (
    <NavCtx.Provider value={nav}>
      <div className="app">
        <TasteMap active={!settings} onSettings={() => { setSettings(true); track('settings_open'); }} />
        <Settings active={settings} onBack={() => setSettings(false)} />
      </div>

      <Sheet open={detailOpen} onClose={closeDetail} z={40} label="Title details">
        {current && (
          <DetailSheet id={current} canGoBack={stack.length > 1}
            onBack={() => setStack((s) => s.slice(0, -1))} onClose={closeDetail} />
        )}
      </Sheet>
      <Sheet open={rateOpen} onClose={closeRate} z={60} label="Rate title">
        {rate && <RateFlow key={rate.key} ids={rate.ids} intro={rate.intro} onClose={closeRate} />}
      </Sheet>
      <Sheet open={guide} onClose={closeGuide} z={70} label="How Teli works">
        <Guide onClose={closeGuide} />
      </Sheet>
      <Sheet open={news.open} onClose={closeNews} z={70} label="What’s new">
        <WhatsNew notes={news.notes} onClose={closeNews} />
      </Sheet>
      {toast && (
        <div className="toast" key={toast.key} role="status">
          <span>{toast.text}</span>
          {toast.undo && <button onClick={() => { toast.undo!(); setToast(null); }}>Undo</button>}
        </div>
      )}
    </NavCtx.Provider>
  );
}
