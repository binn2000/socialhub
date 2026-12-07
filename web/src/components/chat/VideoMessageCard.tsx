"use client";

import React from "react";
import { PlayCircle } from "lucide-react";
import { useVideoPlayer } from "@/context/VideoPlayerContext";
import { videoThumbnailUrl, type VideoMessage } from "@/lib/chat-video";

/** A YouTube video inside a chat bubble: the still, the title, and a click plays it in our player. */
export function VideoMessageCard({ video, isMine }: { video: VideoMessage; isMine: boolean }) {
  const { openVideo } = useVideoPlayer();
  const thumbnail = videoThumbnailUrl(video.id);

  return (
    <button
      type="button"
      onClick={() => {
        const item = { id: video.id, title: video.title, channelTitle: "YouTube", thumbnailUrl: thumbnail };
        openVideo(item, [item]);
      }}
      aria-label={`Phát video: ${video.title}`}
      className={`group block w-64 sm:w-72 text-left rounded-xl overflow-hidden border transition cursor-pointer ${
        isMine
          ? "bg-white/15 border-white/20 hover:bg-white/25 text-white"
          : "bg-surface-muted dark:bg-appBorder-dark border-appBorder-light/70 dark:border-appBorder-dark hover:opacity-95 text-appText-primary dark:text-appText-dark-primary"
      }`}
    >
      <span className="relative block aspect-video bg-black/30">
        {thumbnail && (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={thumbnail} alt="" className="w-full h-full object-cover" loading="lazy" />
        )}
        <span className="absolute inset-0 flex items-center justify-center bg-black/10 group-hover:bg-black/30 transition">
          <PlayCircle className="w-12 h-12 text-white drop-shadow-lg" aria-hidden="true" />
        </span>
      </span>
      <span className="block px-2.5 py-2">
        <span className="block text-xs font-bold line-clamp-2">{video.title}</span>
        <span className="block text-[10px] opacity-70 mt-0.5">YouTube</span>
      </span>
    </button>
  );
}
