'use client';

import { useEffect, useState } from 'react';

/**
 * Instant filter for the product table.
 *
 * Every row is already on the page (the server loads up to 200), so typing
 * filters the rendered rows directly instead of asking the server again - no
 * round trip, no pending state, and it keeps working for the whole loaded set.
 * The server-side `?q=` search stays for deep links; this filters on top of it.
 *
 * Rows opt in with `data-filter-row` and `data-filter-text` (lowercased);
 * `data-filter-empty` marks the empty-state row to reveal when nothing matches.
 */
export function ProductSearch({
  initialQuery,
  placeholder,
  clearLabel,
}: {
  initialQuery: string;
  placeholder: string;
  clearLabel: string;
}) {
  const [query, setQuery] = useState(initialQuery);

  useEffect(() => {
    const needle = query.trim().toLowerCase();
    const rows = Array.from(document.querySelectorAll<HTMLElement>('[data-filter-row]'));
    for (const row of rows) {
      row.hidden = needle !== '' && !(row.dataset.filterText ?? '').includes(needle);
    }
    const empty = document.querySelector<HTMLElement>('[data-filter-empty]');
    if (empty) empty.hidden = rows.some((row) => !row.hidden);
  }, [query]);

  return (
    <div className="relative w-full sm:w-80 flex-shrink-0">
      <input
        type="search"
        value={query}
        onChange={(event) => setQuery(event.target.value)}
        placeholder={placeholder}
        aria-label={placeholder}
        className="w-full h-11 pl-9 pr-8 bg-[var(--surface-2)] border border-[var(--border)] rounded-xl font-mono text-[11px] text-[var(--text)] placeholder:[var(--text-muted)]/50 focus:border-[var(--primary)] focus:ring-0 focus:outline-none transition-colors"
      />
      {query !== '' ? (
        <button
          type="button"
          onClick={() => setQuery('')}
          className="absolute right-3 top-1/2 -translate-y-1/2 px-2 py-0.5 text-[11px] font-mono rounded bg-[var(--surface-2)] border border-[var(--border)] text-[var(--text-muted)] hover:bg-[var(--surface-muted)]"
        >
          {clearLabel}
        </button>
      ) : null}
    </div>
  );
}
