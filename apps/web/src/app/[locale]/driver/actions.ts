'use server';

/**
 * Driver delivery writes, as server actions.
 *
 * ── offline changes when, not what ──────────────────────────────────────────
 *
 * A van in Greater Cairo loses signal, and that is the ordinary condition of the
 * job rather than an edge case. So the driver surface queues an action it could not
 * deliver and replays it later (see lib/delivery/offline-queue.ts).
 *
 * What the queue must not do is change what the database believes. Arrive, sign and
 * fail are still api.* functions running their full validation in one transaction,
 * with arrive-before-sign and account-for-every-stop intact. A queued action the
 * database later refuses is discarded and reported as refused: it is not retried
 * into success, and it is never shown on screen as having happened. A proof of
 * delivery is evidence, and evidence the database refused is not evidence.
 */

import { revalidatePath } from 'next/cache';

import { sql } from 'drizzle-orm';

import { getApiClient } from '@/lib/api/rpc';
import { queryRows, withUserSession } from '@/lib/data';
import { getProofPhotoPutUrl, isProofPhotoKeyFor } from '@/lib/r2';
import { getSession } from '@/lib/session';
import { OK, translateDbError, type DeliveryActionResult } from '@/lib/delivery/errors';

/**
 * A lost response is not a refusal.
 *
 * The offline queue replays an action whose response never arrived. If the
 * database already committed it, the status guard refuses the replay, and the
 * queue would file a completed signature under "refused". The status is the
 * idempotency key: if the stop already reached the state this action records,
 * the action succeeded, and the queue can clear it.
 */
async function stopReached(stopId: string, statuses: string[]): Promise<boolean> {
  const session = await getSession();
  if (!session) return false;
  const { stop, trip } = await withUserSession(async (tx) => {
    const [stop] = await queryRows<{ status: string; trip_id: string }>(
      tx,
      sql`select status, trip_id from delivery_stops where id = ${stopId} limit 1`,
    );
    const [trip] = stop
      ? await queryRows<{ driver_id: string | null }>(
          tx,
          sql`select driver_id from trips where id = ${stop.trip_id} limit 1`,
        )
      : [];
    return { stop, trip };
  });
  if (!stop || !statuses.includes(stop.status)) return false;
  return trip?.driver_id === session.userId;
}

export async function startTripAction(
  _prev: DeliveryActionResult,
  formData: FormData,
): Promise<DeliveryActionResult> {
  const api = await getApiClient();
  const { error } = await api.rpc('start_trip', {
    p_trip_id: String(formData.get('trip_id') ?? ''),
  });

  if (error) return translateDbError(error);

  revalidatePath('/driver');
  return OK;
}

/**
 * Arriving. Position is optional on purpose -- a driver with location services off
 * is an ordinary case, not an error -- so an empty field is null rather than an
 * empty string that would fail the numeric cast.
 */
export async function arriveAtStopAction(
  _prev: DeliveryActionResult,
  formData: FormData,
): Promise<DeliveryActionResult> {
  const lat = String(formData.get('latitude') ?? '');
  const lng = String(formData.get('longitude') ?? '');
  const stopId = String(formData.get('stop_id') ?? '');

  const api = await getApiClient();
  const { error } = await api.rpc('arrive_at_stop', {
    p_stop_id: stopId,
    ...(lat === '' ? {} : { p_latitude: Number(lat) }),
    ...(lng === '' ? {} : { p_longitude: Number(lng) }),
  });

  if (error) {
    // Arrived, delivered or failed all mean the arrival happened (or was
    // superseded by a later event this driver recorded).
    if (await stopReached(stopId, ['ARRIVED', 'DELIVERED', 'FAILED'])) return OK;
    return translateDbError(error);
  }

  revalidatePath('/driver');
  return OK;
}

export async function completeStopAction(
  _prev: DeliveryActionResult,
  formData: FormData,
): Promise<DeliveryActionResult> {
  const signature = String(formData.get('signature_data') ?? '');
  const unsignedReason = String(formData.get('unsigned_reason') ?? '');
  const photoUrl = String(formData.get('photo_url') ?? '');
  const deviceId = String(formData.get('device_id') ?? '');
  const lat = String(formData.get('latitude') ?? '');
  const lng = String(formData.get('longitude') ?? '');

  // A key-shaped photo_url must be the R2 key this server minted for this
  // stop (lib/r2.ts); anything else key-shaped is dropped, never stored, so a
  // client cannot attach another tenant's object to its proof. Legacy full
  // URLs predate R2 keys and are stored as before. Dropping rather than
  // refusing keeps the delivery evidence itself recordable when a photo
  // upload went wrong.
  const stopId = String(formData.get('stop_id') ?? '');
  let storedPhotoUrl = photoUrl;
  if (photoUrl !== '' && !photoUrl.includes('://')) {
    const session = await getSession();
    storedPhotoUrl =
      session && isProofPhotoKeyFor(photoUrl, session.tenantId, stopId) ? photoUrl : '';
  }

  const api = await getApiClient();
  const { error } = await api.rpc('complete_stop', {
    p_stop_id: stopId,
    p_recipient_name: String(formData.get('recipient_name') ?? ''),
    p_meaning: String(formData.get('meaning') ?? ''),
    ...(signature === '' ? {} : { p_signature_data: signature }),
    ...(storedPhotoUrl === '' ? {} : { p_photo_url: storedPhotoUrl }),
    // Stable per handset, not per request: it is what makes two signatures from the
    // same device recognisable later.
    ...(deviceId === '' ? {} : { p_device_id: deviceId }),
    ...(unsignedReason === '' ? {} : { p_unsigned_reason: unsignedReason }),
    ...(lat === '' ? {} : { p_latitude: Number(lat) }),
    ...(lng === '' ? {} : { p_longitude: Number(lng) }),
  });

  if (error) {
    // The proof is written once and the stop is then DELIVERED. A replay after a
    // lost response finds the signature already stored; that is success, not a
    // second delivery and not a refusal.
    if (await stopReached(stopId, ['DELIVERED'])) return OK;
    return translateDbError(error);
  }

  revalidatePath('/driver');
  return OK;
}

/**
 * Upload URL for this stop's proof photo, minted only for the driver assigned
 * to its trip (getProofPhotoPutUrl in lib/r2.ts). The browser PUTs the file
 * straight to R2 with the returned URL, then submits the returned key as the
 * form's photo_url -- which completeStopAction validates before storing. No
 * file input calls this yet; see docs/auth-rewrite/phase-5-storage.md.
 */
export async function requestProofPhotoUploadAction(
  stopId: string,
  contentType: string,
): Promise<{ url: string; key: string } | null> {
  return getProofPhotoPutUrl(stopId, contentType);
}

export async function failStopAction(
  _prev: DeliveryActionResult,
  formData: FormData,
): Promise<DeliveryActionResult> {
  const api = await getApiClient();
  const stopId = String(formData.get('stop_id') ?? '');
  const { error } = await api.rpc('fail_stop', {
    p_stop_id: stopId,
    p_reason: String(formData.get('reason') ?? ''),
  });

  if (error) {
    if (await stopReached(stopId, ['FAILED'])) return OK;
    return translateDbError(error);
  }

  revalidatePath('/driver');
  return OK;
}

/**
 * The physical return of undelivered stock.
 *
 * A failed stop keeps its FAILED status and reason; the stock it still holds is a
 * separate fact. Until this is recorded the run cannot close: the stock would be
 * in transit with no location anyone could find afterwards. The database returns
 * the existing return on a replay, so a retry is harmless.
 */
export async function returnStopAction(
  _prev: DeliveryActionResult,
  formData: FormData,
): Promise<DeliveryActionResult> {
  const api = await getApiClient();
  const { error } = await api.rpc('return_stop', {
    p_stop_id: String(formData.get('stop_id') ?? ''),
    p_reason: String(formData.get('reason') ?? ''),
  });

  if (error) return translateDbError(error);

  revalidatePath('/driver');
  return OK;
}

export async function completeTripAction(
  _prev: DeliveryActionResult,
  formData: FormData,
): Promise<DeliveryActionResult> {
  const api = await getApiClient();
  const { error } = await api.rpc('complete_trip', {
    p_trip_id: String(formData.get('trip_id') ?? ''),
  });

  if (error) return translateDbError(error);

  revalidatePath('/driver');
  return OK;
}