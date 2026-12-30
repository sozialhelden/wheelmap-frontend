import { describe, expect, it } from "vitest";
import { parseUserAgentString } from "~/hooks/useUserAgent";
import type { AnyFeature } from "./AnyFeature";
import { generateBingMapsUrl, generateMapsUrl } from "./generateMapsUrls";

const feature = {
  geometry: { type: "Point", coordinates: [-46.63, -23.55] },
} as AnyFeature;

describe("generateMapsUrl", () => {
  it("opens a web map on Windows without a registered Maps app", () => {
    const windows = parseUserAgentString(
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64)",
    );
    const { url } = generateMapsUrl(windows, feature, "Ação & B #1");
    const target = new URL(url ?? "");
    expect(target.origin).toBe("https://www.bing.com");
    expect(target.pathname).toBe("/maps");
    expect(target.searchParams.get("sp")).toBe(
      "point.-23.55_-46.63_Ação & B #1",
    );
    expect(target.hash).toBe("");
  });

  it("does not build a pin for a missing geometry", () => {
    expect(generateBingMapsUrl({} as AnyFeature, "Park")).toBeNull();
  });

  it.each([
    ["Mozilla/5.0 (Linux; Android 13)", "geo:"],
    [
      "Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X)",
      "http://maps.apple.com/",
    ],
  ])("keeps the existing link for %s", (ua, prefix) => {
    const { url } = generateMapsUrl(parseUserAgentString(ua), feature, "Park");
    expect(url?.startsWith(prefix)).toBe(true);
  });
});
