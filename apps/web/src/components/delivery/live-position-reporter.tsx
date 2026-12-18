'use client';

import { useTranslations } from 'next-intl';

import { useLivePosition } from '@/lib/delivery/use-live-position';

/**
 * Mounts the position reporting for the driver surface.
 *
 * A separate component for one reason: the driver page is a server component, and the hook
 * is a client one. Rendering `<LivePositionReporter tripId={...} />` keeps the geolocation
 * lifecycle in a client boundary while the page that owns the run stays a server
 * component that reads through RLS.
 *
 * The only UI is a visually hidden status line, and only when permission was denied. A
 * driver does not need a widget telling them location is shared -- that consent is asked
 * once by the browser -- but a denial means the dispatcher silently loses the van, so it
 * is announced instead of being swallowed.
 */
export function LivePositionReporter({
  tripId,
  enabled,
}: {
  tripId: string;
  enabled: boolean;
}) {
  const { state } = useLivePosition({ tripId, enabled });
  const t = useTranslations('deliveries.driver');
  // The live region stays mounted: a region inserted at the same time as its text is
  // not reliably announced.
  return (
    <p role="status" className="sr-only">
      {state === 'denied' ? t('positionDenied') : ''}
    </p>
  );
}
