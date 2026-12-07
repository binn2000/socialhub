import { describe, expect, it } from "vitest";
import config from "../../tailwind.config";

type Palette = Record<string, string | Record<string, string>>;
const colors = (config.theme?.extend as { colors: Palette }).colors;

function pick(group: string, key: string): string {
  const entry = colors[group];
  const value = typeof entry === "string" ? entry : entry[key];
  if (!value) throw new Error(`missing color ${group}.${key}`);
  return value;
}

function luminance(hex: string): number {
  const n = parseInt(hex.slice(1), 16);
  const [r, g, b] = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

function contrast(a: string, b: string): number {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

describe("colour contrast (WCAG AA, 4.5:1 for text)", () => {
  const lightSurfaces = [pick("surface", "light"), pick("surface", "muted"), pick("appBg", "light")];
  const darkSurfaces = [pick("surface", "dark"), pick("surface", "dark-muted"), pick("appBg", "dark")];

  it("secondary text on every light surface", () => {
    for (const bg of lightSurfaces) {
      expect(contrast(pick("appText", "secondary"), bg)).toBeGreaterThanOrEqual(4.5);
    }
  });

  it("secondary and primary text on every dark surface", () => {
    for (const bg of darkSurfaces) {
      expect(contrast(pick("appText", "dark-secondary"), bg)).toBeGreaterThanOrEqual(4.5);
      expect(contrast(pick("appText", "dark-primary"), bg)).toBeGreaterThanOrEqual(4.5);
    }
  });

  it("brand text: the normal brand on light surfaces, the light brand on dark ones", () => {
    for (const bg of lightSurfaces) {
      expect(contrast(pick("brand", "DEFAULT"), bg)).toBeGreaterThanOrEqual(4.5);
    }
    // The normal brand colour is only ~2.5:1 on dark surfaces; globals.css swaps in brand.light there.
    for (const bg of darkSurfaces) {
      expect(contrast(pick("brand", "DEFAULT"), bg)).toBeLessThan(4.5);
      expect(contrast(pick("brand", "light"), bg)).toBeGreaterThanOrEqual(4.5);
    }
  });

  it("white text on the brand button", () => {
    expect(contrast("#FFFFFF", pick("brand", "DEFAULT"))).toBeGreaterThanOrEqual(4.5);
    expect(contrast("#FFFFFF", pick("brand", "hover"))).toBeGreaterThanOrEqual(4.5);
  });
});
