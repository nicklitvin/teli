import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { DetailSheet } from './components/DetailSheet';
import { PlanetIcon, RocketIcon, UserIcon } from './components/Icons';
import { RateFlow } from './components/RateFlow';
import { Sheet } from './components/Sheet';
import { pendingIds, useStore } from './lib/store';
import { NavCtx, type Nav } from './nav';
import { ForYou } from './screens/ForYou';
import { Profile } from './screens/Profile';
import { TasteMap } from './screens/TasteMap';

type Tab = 'foryou' | 'map' | 'profile';

const TABS: { id: Tab; label: string; Icon: typeof PlanetIcon }[] = [
  { id: 'foryou', label: 'For You', Icon: RocketIcon },
  { id: 'map', label: 'Galaxy', Icon: PlanetIcon },
  { id: 'profile', label: 'Profile', Icon: UserIcon },
];

export default function App() {
  const [tab, setTab] = useState<Tab>('foryou');
  const [searchFocus, setSearchFocus] = useState(0);

  // Detail sheets form a stack so "More like this" can drill in and back out.
  const [stack, setStack] = useState<string[]>([]);
  const [detailOpen, setDetailOpen] = useState(false);
  const detailOpenRef = useRef(false);

  const [rate, setRate] = useState<{ ids: string[]; intro?: boolean; key: number } | null>(null);
  const [rateOpen, setRateOpen] = useState(false);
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
    notify(text, undo) {
      setToast({ text, undo, key: Date.now() });
    },
  }), []);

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

  // Search lives on the Galaxy: go there with the cursor in its search bar.
  const goSearch = () => {
    setTab('map');
    setSearchFocus((n) => n + 1);
  };

  const current = stack[stack.length - 1];

  return (
    <NavCtx.Provider value={nav}>
      <div className="app">
        <ForYou active={tab === 'foryou'} onSearch={goSearch} />
        <TasteMap active={tab === 'map'} searchKey={searchFocus} />
        <Profile active={tab === 'profile'} onSearch={goSearch} />

        <nav className="tabbar">
          {TABS.map(({ id, label, Icon }) => (
            <button key={id} className={tab === id ? 'on' : ''} onClick={() => setTab(id)} aria-current={tab === id}>
              <Icon size={22} />
              <span>{label}</span>
            </button>
          ))}
        </nav>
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
      {toast && (
        <div className="toast" key={toast.key} role="status">
          <span>{toast.text}</span>
          {toast.undo && <button onClick={() => { toast.undo!(); setToast(null); }}>Undo</button>}
        </div>
      )}
    </NavCtx.Provider>
  );
}
