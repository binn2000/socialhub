/**
 * A YouTube video shared in a chat travels as plain text, like replies and stickers:
 *
 *     [video:<11-character id>:<title>]
 *     <optional note>
 *
 * Only the id and the title are in the message. The picture is built here from the validated id
 * (i.ytimg.com), and the player is YouTube's own embed: nothing is stored or downloaded, and a
 * message cannot make another person's browser open an address the sender chose.
 */
import { isYoutubeId } from "@/lib/youtube";

export interface VideoMessage {
  id: string;
  title: string;
  /** What the sender wrote next to the video, if anything. */
  note: string;
}

const MAX_TITLE = 100;

/** A title that fits inside the brackets: no line breaks, no "]", at most 100 characters. */
export function cleanVideoTitle(title: string): string {
  const flat = title.replace(/[\r\n\]\[]+/g, " ").replace(/\s+/g, " ").trim();
  return flat.length > MAX_TITLE ? `${flat.slice(0, MAX_TITLE - 1).trimEnd()}…` : flat;
}

export function buildVideoMessage(id: string, title: string, note = ""): string {
  if (!isYoutubeId(id)) throw new Error("Not a YouTube video id");
  const head = `[video:${id}:${cleanVideoTitle(title) || "Video YouTube"}]`;
  const written = note.trim();
  return written ? `${head}\n${written}` : head;
}

const PATTERN = /^\[video:([A-Za-z0-9_-]{11}):([^\]\n]*)\](?:\n([\s\S]*))?$/;

/** Reads a video message, or null when the text is not one (or the id is not a real id). */
export function parseVideoMessage(text?: string | null): VideoMessage | null {
  if (!text) return null;
  const match = text.match(PATTERN);
  if (!match) return null;
  return { id: match[1], title: match[2].trim() || "Video YouTube", note: (match[3] ?? "").trim() };
}

/** The still picture of a video, from the id only. */
export function videoThumbnailUrl(id: string): string | null {
  return isYoutubeId(id) ? `https://i.ytimg.com/vi/${id}/mqdefault.jpg` : null;
}
