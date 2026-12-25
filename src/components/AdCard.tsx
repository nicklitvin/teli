import { useEffect, useRef, useState } from 'react';
import { ADSENSE } from '../lib/ads';

/** An ad in the row of cards. Asked for once you're close to it, then kept, so swiping back doesn't ask for another. */
export function AdCard({ near }: { near: boolean }) {
  const [wanted, setWanted] = useState(near);
  if (near && !wanted) setWanted(true);
  const asked = useRef(false);
  useEffect(() => {
    if (!wanted || asked.current) return;
    asked.current = true;
    const w = window as { adsbygoogle?: unknown[] };
    try {
      (w.adsbygoogle ??= []).push({});
    } catch {
      /* no ad this time */
    }
  }, [wanted]);
  return (
    <div className="sky-card ad-card">
      <small>Advertisement</small>
      {wanted && <ins className="adsbygoogle" data-ad-client={ADSENSE.client} data-ad-slot={ADSENSE.slot} />}
    </div>
  );
}
