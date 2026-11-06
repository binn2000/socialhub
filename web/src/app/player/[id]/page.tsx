import { notFound } from "next/navigation";
import { isYoutubeId, youtubeEmbedUrl } from "@/lib/youtube";

/**
 * A page that only holds YouTube's embedded player, filling the window.
 *
 * Why it exists: YouTube refuses to play ("Video player configuration error", error 153) when the embed is
 * opened directly in a window, or inside a document that has no real address (the about:blank document of a
 * Picture-in-Picture window), because it cannot see which site embeds it. The floating windows therefore show
 * this page, whose address is on our own origin, and this page embeds YouTube with a proper referrer.
 */
export default function PlayerPage({ params }: { params: { id: string } }) {
  const src = isYoutubeId(params.id) ? youtubeEmbedUrl(params.id) : null;
  if (!src) notFound();

  return (
    <iframe
      src={src}
      title="YouTube"
      className="fixed inset-0 w-full h-full border-0 bg-black"
      allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
      allowFullScreen
      referrerPolicy="strict-origin-when-cross-origin"
    />
  );
}
