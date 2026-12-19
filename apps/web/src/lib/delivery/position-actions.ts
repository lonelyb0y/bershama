'use server';

import { getApiClient } from '@/lib/api/rpc';

export interface PositionFix {
  tripId: string;
  latitude: number;
  longitude: number;
  recordedAt: string;
}

/**
 * One position fix from the driver's device.
 *
 * A server action rather than a browser database client: the browser never
 * holds database credentials, and api.report_position does the authorization
 * (this driver, this trip, ordering guard) inside the database.
 */
export async function reportPositionAction(
  input: PositionFix,
): Promise<{ ok: boolean; message?: string }> {
  const api = await getApiClient();
  const { error } = await api.rpc('report_position', {
    p_trip_id: input.tripId,
    p_latitude: input.latitude,
    p_longitude: input.longitude,
    p_recorded_at: input.recordedAt,
  });
  return error ? { ok: false, message: error.message } : { ok: true };
}
