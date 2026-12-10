// What an event's QR code holds: this prefix followed by the event's id.
// (The organizer portal will make the codes; the app only reads them.)
export const EVENT_QR_PREFIX = 'wheeln://event/';

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Returns the event id inside a scanned QR code, or null if it is not a Wheeln event code
export function parseEventQr(scanned: string): string | null {
  const text = scanned.trim();
  if (!text.toLowerCase().startsWith(EVENT_QR_PREFIX)) return null;
  const id = text.slice(EVENT_QR_PREFIX.length);
  return UUID_PATTERN.test(id) ? id.toLowerCase() : null;
}
