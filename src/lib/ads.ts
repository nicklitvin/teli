import { useEffect, useState } from 'react';

/**
 * Google AdSense, for the ads between cards on the web: the publisher ID (the same account as Orbit
 * Hop's ads) and the number of a display ad unit made for Teli. With either empty there are no ads
 * and nothing is loaded from Google. (The iOS app uses AdMob instead; its IDs are in ios/project.yml.)
 * AdSense also needs public/ads.txt, with the same publisher ID.
 */
const CLIENT: string = 'ca-pub-9446797371239289';
const SLOT: string = '';
export const ADSENSE = { client: CLIENT, slot: SLOT };

/** Titles between ads: two, then an ad. */
const EVERY = 2;

/** Which slot of the row a card is in, with an ad after every `EVERY` cards. */
export const slotOf = (card: number) => card + Math.floor(card / EVERY);
/** How far along the cards a place in the row is: it waits at the card before while an ad is up. */
export const cardAt = (slot: number) => {
  const group = Math.floor(slot / (EVERY + 1));
  const into = slot - group * (EVERY + 1);
  return group * EVERY + Math.min(into, EVERY - 1) + Math.max(0, into - EVERY);
};
export const isAd = (slot: number) => slot % (EVERY + 1) === EVERY;

let script: Promise<boolean> | null = null;
function load() {
  script ??= new Promise((done) => {
    const s = document.createElement('script');
    s.async = true;
    s.crossOrigin = 'anonymous';
    s.src = `https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=${CLIENT}`;
    s.onload = () => done(true);
    s.onerror = () => done(false); // blocked or offline: the row just has no ads
    document.head.append(s);
  });
  return script;
}

/** Whether there are ads to show: set up, and Google's script has loaded. */
export function useAds() {
  const [ready, setReady] = useState(false);
  useEffect(() => {
    if (!CLIENT || !SLOT) return;
    let on = true;
    load().then((ok) => on && setReady(ok));
    return () => {
      on = false;
    };
  }, []);
  return ready;
}
