'use client';

import dynamic from 'next/dynamic';
import { useEffect, useRef, useState } from 'react';

import type { BarPoint } from '@/components/dashboard/charts';

const BarTrendChart = dynamic(
  () => import('@/components/dashboard/charts').then((charts) => charts.BarTrendChart),
  { ssr: false, loading: () => <ChartSkeleton /> },
);

function ChartSkeleton() {
  return (
    <div
      aria-hidden
      data-testid="bar-trend-skeleton"
      className="h-full w-full animate-pulse rounded-xl bg-[var(--surface-2)]"
    />
  );
}

/**
 * Loads the chart module only when the panel is near the viewport.
 *
 * The chart is a client component with an animation library behind it, and it
 * sits in a fixed 280px secondary panel. The same numbers are printed in the
 * table beside it, so the page stays useful while this is still a skeleton.
 */
export function DeferredBarTrendChart({
  points,
  ariaLabel,
}: {
  points: BarPoint[];
  ariaLabel: string;
}) {
  const holder = useRef<HTMLDivElement>(null);
  // Browsers without IntersectionObserver get the chart immediately. This is
  // decided in the initializer, not in the effect: a direct setState in an
  // effect cascades a render, and the lint rule that catches it is right.
  const [near, setNear] = useState(() => typeof IntersectionObserver === 'undefined');

  useEffect(() => {
    const element = holder.current;
    if (!element || typeof IntersectionObserver === 'undefined') return;
    const observer = new IntersectionObserver(
      (entries) => {
        if (entries.some((entry) => entry.isIntersecting)) {
          setNear(true);
          observer.disconnect();
        }
      },
      { rootMargin: '200px' },
    );
    observer.observe(element);
    return () => observer.disconnect();
  }, []);

  return (
    <div ref={holder} className="h-full w-full">
      {near ? <BarTrendChart points={points} ariaLabel={ariaLabel} /> : <ChartSkeleton />}
    </div>
  );
}
