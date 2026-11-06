import { describe, expect, it } from "vitest";
import {
  formatDuration,
  isYoutubeId,
  youtubeEmbedUrl,
  youtubeWatchUrl,
  playerPageUrl,
  YOUTUBE_CATEGORIES,
} from "@/lib/youtube";

describe("youtube helpers", () => {
  it("only accepts real 11-character ids and builds the privacy-enhanced embed url", () => {
    expect(isYoutubeId("dQw4w9WgXcQ")).toBe(true);
    expect(isYoutubeId("dQw4w9WgXc")).toBe(false);
    expect(isYoutubeId('dQw4w9WgXc"')).toBe(false);
    expect(youtubeEmbedUrl("dQw4w9WgXcQ")).toBe(
      "https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ?rel=0&modestbranding=1&autoplay=1"
    );
    expect(youtubeEmbedUrl("dQw4w9WgXcQ", false)).not.toContain("autoplay");
    // A url or script smuggled in as an id never becomes an iframe source.
    expect(youtubeEmbedUrl("javascript:alert(1)")).toBeNull();
    expect(youtubeEmbedUrl("../../evil")).toBeNull();
    expect(youtubeWatchUrl("dQw4w9WgXcQ")).toBe(
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
    );
    expect(YOUTUBE_CATEGORIES.length).toBeGreaterThan(5);
  });

  it("formats durations", () => {
    expect(formatDuration(3723)).toBe("1:02:03");
    expect(formatDuration(75)).toBe("1:15");
    expect(formatDuration(5)).toBe("0:05");
    expect(formatDuration(null)).toBe("");
  });

  it("builds the address of our own player page (never the YouTube embed address, which gives error 153)", () => {
    expect(playerPageUrl("dQw4w9WgXcQ", "https://app.example.com")).toBe(
      "https://app.example.com/player/dQw4w9WgXcQ"
    );
    expect(playerPageUrl("a/b", "https://x")).toBe("https://x/player/a%2Fb");
    expect(playerPageUrl("dQw4w9WgXcQ", "https://x")).not.toContain("youtube");
  });
});
