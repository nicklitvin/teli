import type { SVGProps } from 'react';

type P = SVGProps<SVGSVGElement> & { size?: number };

function Svg({ size = 24, children, ...rest }: P) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2}
      strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" {...rest}>
      {children}
    </svg>
  );
}

export const SparklesIcon = (p: P) => (
  <Svg {...p}>
    <path d="M12 3l1.9 4.6L18.5 9.5l-4.6 1.9L12 16l-1.9-4.6L5.5 9.5l4.6-1.9z" fill="currentColor" stroke="none" />
    <path d="M19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8z" fill="currentColor" stroke="none" />
  </Svg>
);
export const SearchIcon = (p: P) => (
  <Svg {...p}><circle cx="11" cy="11" r="7" /><path d="M20 20l-3.5-3.5" /></Svg>
);

export const PlusIcon = (p: P) => <Svg {...p}><path d="M12 5v14M5 12h14" /></Svg>;
/** A magnifying glass with a plus in it, or a minus. */
export const ZoomIcon = ({ out, ...p }: P & { out?: boolean }) => (
  <Svg {...p}><circle cx="10.5" cy="10.5" r="7.5" /><path d={`M20.5 20.5L16 16M7.3 10.5h6.4${out ? '' : 'M10.5 7.3v6.4'}`} /></Svg>
);
export const CheckIcon = (p: P) => <Svg {...p}><path d="M5 12.5l4.5 4.5L19 7.5" /></Svg>;
export const XIcon = (p: P) => <Svg {...p}><path d="M6 6l12 12M18 6L6 18" /></Svg>;
export const ChevronLeft = (p: P) => <Svg {...p}><path d="M15 5l-7 7 7 7" /></Svg>;
export const ChevronRight = (p: P) => <Svg {...p}><path d="M9 5l7 7-7 7" /></Svg>;

export const BookmarkIcon = ({ filled, ...p }: P & { filled?: boolean }) => (
  <Svg {...p}><path d="M6 4h12v17l-6-4-6 4z" fill={filled ? 'currentColor' : 'none'} /></Svg>
);
export const EyeSlashIcon = (p: P) => (
  <Svg {...p}>
    <path d="M3 3l18 18" />
    <path d="M10.6 5.1A10 10 0 0112 5c5 0 9 4.5 10 7a13 13 0 01-2.9 4M6.6 6.6C4.3 8 2.7 10.2 2 12c1 2.5 5 7 10 7a9.8 9.8 0 005.4-1.6" />
    <path d="M9.9 9.9a3 3 0 004.2 4.2" />
  </Svg>
);
export const TrashIcon = (p: P) => (
  <Svg {...p}><path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3" /></Svg>
);
export const StarIcon = (p: P) => (
  <Svg {...p}>
    <path d="M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.9l-5.2 2.7 1-5.8-4.3-4.1 5.9-.9z" fill="currentColor" stroke="none" />
  </Svg>
);
export const ThumbIcon = ({ down, ...p }: P & { down?: boolean }) => (
  <Svg {...p} style={down ? { transform: 'scaleY(-1)' } : undefined}>
    <path d="M7 11v9H4v-9zM7 11l4-8a2.5 2.5 0 012.5 3L13 10h5.5a2 2 0 012 2.3l-1.2 6A2 2 0 0117.3 20H7" />
  </Svg>
);
export const MehIcon = (p: P) => (
  <Svg {...p}><circle cx="12" cy="12" r="9" /><path d="M8 15h8" /><circle cx="9" cy="10" r=".8" fill="currentColor" /><circle cx="15" cy="10" r=".8" fill="currentColor" /></Svg>
);
/** Paused: stopped partway through. */
export const PauseIcon = (p: P) => (
  <Svg {...p}><circle cx="12" cy="12" r="9" /><path d="M10 9v6M14 9v6" /></Svg>
);

export const DownloadIcon = (p: P) => <Svg {...p}><path d="M12 4v11M7 10.5l5 5 5-5M5 20h14" /></Svg>;
export const UploadIcon = (p: P) => <Svg {...p}><path d="M12 15.5V4M7 9l5-5 5 5M5 20h14" /></Svg>;


export const GearIcon = (p: P) => (
  <Svg {...p}>
    <circle cx="12" cy="12" r="3" />
    <path d="M19.4 15a1.7 1.7 0 00.3 1.8l.1.1a2 2 0 11-2.8 2.8l-.1-.1a1.7 1.7 0 00-1.8-.3 1.7 1.7 0 00-1 1.5V21a2 2 0 11-4 0v-.1a1.7 1.7 0 00-1.1-1.5 1.7 1.7 0 00-1.8.3l-.1.1a2 2 0 11-2.8-2.8l.1-.1a1.7 1.7 0 00.3-1.8 1.7 1.7 0 00-1.5-1H3a2 2 0 110-4h.1a1.7 1.7 0 001.5-1.1 1.7 1.7 0 00-.3-1.8l-.1-.1a2 2 0 112.8-2.8l.1.1a1.7 1.7 0 001.8.3H9a1.7 1.7 0 001-1.5V3a2 2 0 114 0v.1a1.7 1.7 0 001 1.5 1.7 1.7 0 001.8-.3l.1-.1a2 2 0 112.8 2.8l-.1.1a1.7 1.7 0 00-.3 1.8V9a1.7 1.7 0 001.5 1H21a2 2 0 110 4h-.1a1.7 1.7 0 00-1.5 1z" />
  </Svg>
);
export const FilterIcon = (p: P) => <Svg {...p}><path d="M4 6h16M7 12h10M10 18h4" /></Svg>;
export const ChartIcon = (p: P) => <Svg {...p}><path d="M4 20h16M7 16v-5M12 16V5M17 16V9" /></Svg>;
export const HelpIcon = (p: P) => <Svg {...p}><circle cx="12" cy="12" r="8.5" /><path d="M9.6 9.6a2.5 2.5 0 1 1 3.6 2.2c-.8.4-1.2.9-1.2 1.7M12 16.4v.1" /></Svg>;
export const LockIcon = (p: P) => <Svg {...p}><rect x="5" y="10.5" width="14" height="9.5" rx="2" /><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5" /></Svg>;
export const HandIcon = (p: P) => <Svg {...p}><path d="M12 3v18M3 12h18M9.5 5.5L12 3l2.5 2.5M9.5 18.5L12 21l2.5-2.5M5.5 9.5L3 12l2.5 2.5M18.5 9.5L21 12l-2.5 2.5" /></Svg>;
export const RefreshIcon = (p: P) => (
  <Svg {...p}><path d="M20 12a8 8 0 1 1-2.34-5.66" /><path d="M20 4v5h-5" /></Svg>
);
export const GridIcon = (p: P) => (
  <Svg {...p}><rect x="4" y="4" width="6.5" height="6.5" rx="1.5" /><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5" /><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5" /><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5" /></Svg>
);
export const FilmIcon = (p: P) => (
  <Svg {...p}><rect x="3" y="4.5" width="18" height="15" rx="2.5" /><path d="M7.5 4.5v15M16.5 4.5v15M3 12h18M3 8.2h4.5M3 15.8h4.5M16.5 8.2H21M16.5 15.8H21" /></Svg>
);
export const TvIcon = (p: P) => <Svg {...p}><rect x="3" y="7.5" width="18" height="12.5" rx="2.5" /><path d="M8 3l4 4.5L16 3" /></Svg>;
export const ClockIcon = (p: P) => <Svg {...p}><circle cx="12" cy="12" r="8.5" /><path d="M12 7.5V12l3 2" /></Svg>;
export const HourglassIcon = (p: P) => <Svg {...p}><path d="M6 3.5h12M6 20.5h12M7.5 3.5c0 5 3.3 6 4.5 8.5 1.2-2.5 4.5-3.5 4.5-8.5M7.5 20.5c0-5 3.3-6 4.5-8.5 1.2 2.5 4.5 3.5 4.5 8.5" /></Svg>;
export const TrophyIcon = (p: P) => (
  <Svg {...p}><path d="M7.5 4h9v5.5a4.5 4.5 0 01-9 0zM7.5 6H4c0 3 1.3 4.8 3.9 5M16.5 6H20c0 3-1.3 4.8-3.9 5M12 14v3.5M8.5 20.5h7" /></Svg>
);
export const LetterIcon = (p: P) => <Svg {...p}><path d="M5 7.5V5h14v2.5M12 5v14M9 19h6" /></Svg>;
export const ImageIcon = (p: P) => (
  <Svg {...p}><rect x="3.5" y="4" width="17" height="16" rx="2.5" /><circle cx="9" cy="9.5" r="1.6" /><path d="M4 17l4.5-4 3.5 3 3.5-3.5 5 4.5" /></Svg>
);
