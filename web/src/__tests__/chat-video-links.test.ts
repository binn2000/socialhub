import { describe, expect, it } from "vitest";
import { buildVideoMessage, cleanVideoTitle, parseVideoMessage, videoThumbnailUrl } from "@/lib/chat-video";
import { splitLinks } from "@/lib/linkify";
import { formatMessagePreview } from "@/lib/chat-emojis-stickers";

const ID = "dQw4w9WgXcQ";

describe("video messages", () => {
  it("builds and reads a message with and without a note", () => {
    expect(buildVideoMessage(ID, "Bài hát hay")).toBe(`[video:${ID}:Bài hát hay]`);
    expect(parseVideoMessage(`[video:${ID}:Bài hát hay]`)).toEqual({ id: ID, title: "Bài hát hay", note: "" });
    const withNote = buildVideoMessage(ID, "Tiêu đề: có dấu hai chấm", "Xem đi nhé!\nHay lắm");
    expect(parseVideoMessage(withNote)).toEqual({
      id: ID,
      title: "Tiêu đề: có dấu hai chấm",
      note: "Xem đi nhé!\nHay lắm",
    });
  });

  it("keeps a title from breaking out of the brackets", () => {
    expect(cleanVideoTitle("a]b[c\nd")).toBe("a b c d");
    expect(cleanVideoTitle("x".repeat(300)).length).toBeLessThanOrEqual(100);
    expect(parseVideoMessage(buildVideoMessage(ID, "a] [video:aaaaaaaaaaa:evil"))?.id).toBe(ID);
  });

  it("refuses anything that is not a real id", () => {
    expect(() => buildVideoMessage("short", "x")).toThrow();
    expect(parseVideoMessage("[video:short:x]")).toBeNull();
    expect(parseVideoMessage("[video:../../evil1:x]")).toBeNull();
    expect(parseVideoMessage("[video:" + ID + ":x] trailing")).toBeNull();
    expect(parseVideoMessage("hello")).toBeNull();
    expect(videoThumbnailUrl("javascript:alert(1)")).toBeNull();
    expect(videoThumbnailUrl(ID)).toBe(`https://i.ytimg.com/vi/${ID}/mqdefault.jpg`);
  });

  it("shows a short preview in lists", () => {
    expect(formatMessagePreview(`[video:${ID}:Bài hát hay]`)).toBe("🎬 Bài hát hay");
    expect(formatMessagePreview(`[video:${ID}:Bài hát hay]\nNghe đi`)).toBe("🎬 Bài hát hay");
  });
});

describe("splitLinks", () => {
  it("finds http(s) addresses and leaves the sentence punctuation outside", () => {
    expect(splitLinks("Xem https://example.com/a?b=1, nhé.")).toEqual([
      { type: "text", value: "Xem " },
      { type: "link", value: "https://example.com/a?b=1", href: "https://example.com/a?b=1" },
      { type: "text", value: ", nhé." },
    ]);
    expect(splitLinks("(https://example.com)")[1]).toMatchObject({ type: "link", value: "https://example.com" });
  });

  it("keeps a closing bracket that belongs to the address", () => {
    const [, link] = splitLinks("a https://vi.wikipedia.org/wiki/Hà_Nội_(thành_phố) b");
    expect(link).toMatchObject({ value: "https://vi.wikipedia.org/wiki/Hà_Nội_(thành_phố)" });
  });

  it("never links other schemes or words without a dot", () => {
    expect(splitLinks("javascript:alert(1) data:text/html,x file:///etc/passwd")).toEqual([
      { type: "text", value: "javascript:alert(1) data:text/html,x file:///etc/passwd" },
    ]);
    expect(splitLinks("http://abc")).toEqual([{ type: "text", value: "http://abc" }]);
    expect(splitLinks("chữ thường")).toEqual([{ type: "text", value: "chữ thường" }]);
  });
});
