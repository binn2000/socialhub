/** A piece of message text: plain, or a web address that can be opened. */
export type LinkSegment = { type: "text"; value: string } | { type: "link"; value: string; href: string };

const URL_PATTERN = /https?:\/\/[^\s<>"'`]+/gi;
// Punctuation that usually ends a sentence, not an address.
const TRAILING = /[.,;:!?)\]}»”’…]+$/;

/**
 * Splits text into plain parts and http(s) links. Only http and https are ever linked, never
 * javascript:, data: or file:, and a trailing full stop or bracket stays outside the link.
 */
export function splitLinks(text: string): LinkSegment[] {
  const segments: LinkSegment[] = [];
  let last = 0;
  for (const match of Array.from(text.matchAll(URL_PATTERN))) {
    let url = match[0];
    const start = match.index ?? 0;
    // A closing bracket belongs to the address when it has an opening one inside (Wikipedia links).
    let trimmed = url.replace(TRAILING, "");
    if (url.endsWith(")") && (trimmed.match(/\(/g) ?? []).length > (trimmed.match(/\)/g) ?? []).length) {
      trimmed = url.replace(/[.,;:!?\]}»”’…]+$/, "");
    }
    url = trimmed;
    try {
      const parsed = new URL(url);
      if (parsed.protocol !== "http:" && parsed.protocol !== "https:") continue;
      if (!parsed.hostname.includes(".") && parsed.hostname !== "localhost") continue;
    } catch {
      continue;
    }
    if (start > last) segments.push({ type: "text", value: text.slice(last, start) });
    segments.push({ type: "link", value: url, href: url });
    last = start + url.length;
  }
  if (last < text.length) segments.push({ type: "text", value: text.slice(last) });
  return segments;
}
