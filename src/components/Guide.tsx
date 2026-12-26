import { BookmarkIcon, FilterIcon, HandIcon, SparklesIcon, StarIcon, ZoomIcon } from './Icons';

// Keep in step with ios/Teli/Views/GuideView.swift.
const STEPS: { Icon: typeof StarIcon; title: string; text: string }[] = [
  { Icon: SparklesIcon, title: 'Swipe your picks', text: 'Each card is something to watch. The map flies to it as you swipe.' },
  { Icon: StarIcon, title: 'Rate what you’ve seen', text: 'Good, ok, bad or didn’t finish. Every rating makes your picks better.' },
  { Icon: BookmarkIcon, title: 'Save or hide', text: 'Bookmark a title for later, or tap the crossed-out eye to see less like it.' },
  { Icon: HandIcon, title: 'Explore the map', text: 'Every dot is a title, near others like it. Drag to look around and tap a name to open it.' },
  { Icon: ZoomIcon, title: 'Zoom with one thumb', text: 'Tap the zoom button to go in, slide on it to go either way, or double-tap for the whole map.' },
  { Icon: FilterIcon, title: 'Search and filter', text: 'Find any title, or narrow things by genre, decade and more. What you’ve watched and saved is there too.' },
];

/** How Teli works, on one page: shown on the first visit, and from Settings. */
export function Guide({ onClose }: { onClose: () => void }) {
  return (
    <div className="guide">
      <div className="guide-body">
        <h2>How Teli works</h2>
        <p>Find your next movie or show on a map of them all.</p>
        <ul>
          {STEPS.map(({ Icon, title, text }) => (
            <li key={title}>
              <span><Icon size={20} /></span>
              <div><strong>{title}</strong><small>{text}</small></div>
            </li>
          ))}
        </ul>
      </div>
      <footer className="filters-foot"><button onClick={onClose}>Got it</button></footer>
    </div>
  );
}
