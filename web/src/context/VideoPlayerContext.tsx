"use client";

import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { createPortal } from "react-dom";
import { usePathname } from "next/navigation";
import {
  X,
  Loader2,
  Share2,
  Link2,
  Check,
  PictureInPicture2,
  Maximize2,
  SkipForward,
  SkipBack,
  ExternalLink,
  Send,
  ListVideo,
  Search,
  GripHorizontal,
  AppWindow,
} from "lucide-react";
import { clientFetch } from "@/lib/client-api";
import { buildVideoMessage } from "@/lib/chat-video";
import { timeAgo } from "@/lib/time-ago";
import {
  formatDuration,
  youtubeEmbedUrl,
  playerPageUrl,
  youtubeWatchUrl,
  type YoutubeVideo,
} from "@/lib/youtube";
import { UserAvatar } from "@/components/ui/UserAvatar";
import type { Conversation } from "@/types";

interface DocumentPictureInPicture {
  requestWindow: (options?: { width?: number; height?: number }) => Promise<Window>;
  window: Window | null;
}

declare global {
  interface Window {
    documentPictureInPicture?: DocumentPictureInPicture;
  }
}

interface VideoPlayerContextValue {
  playing: YoutubeVideo | null;
  playlist: YoutubeVideo[];
  isMiniPlayer: boolean;
  isPipWindowOpen: boolean;
  sharingVideo: YoutubeVideo | null;
  openVideo: (video: YoutubeVideo, list?: YoutubeVideo[], mini?: boolean) => void;
  closeVideo: () => void;
  setIsMiniPlayer: (mini: boolean) => void;
  setSharingVideo: (video: YoutubeVideo | null) => void;
  updatePlaylist: (list: YoutubeVideo[]) => void;
  openExternalPip: () => Promise<void>;
}

const VideoPlayerContext = createContext<VideoPlayerContextValue | null>(null);

export function useVideoPlayer(): VideoPlayerContextValue {
  const ctx = useContext(VideoPlayerContext);
  if (!ctx) {
    // Safe fallback for unit tests or isolated renders outside provider
    return {
      playing: null,
      playlist: [],
      isMiniPlayer: false,
      isPipWindowOpen: false,
      sharingVideo: null,
      openVideo: () => {},
      closeVideo: () => {},
      setIsMiniPlayer: () => {},
      setSharingVideo: () => {},
      updatePlaylist: () => {},
      openExternalPip: async () => {},
    };
  }
  return ctx;
}

export function channelGradient(name: string): string {
  const gradients = [
    "from-rose-500 to-orange-500",
    "from-violet-600 to-indigo-500",
    "from-emerald-500 to-teal-600",
    "from-sky-500 to-blue-600",
    "from-amber-500 to-pink-500",
    "from-fuchsia-500 to-purple-600",
  ];
  let hash = 0;
  for (let i = 0; i < name.length; i++) {
    hash = (hash * 31 + name.charCodeAt(i)) | 0;
  }
  return gradients[Math.abs(hash) % gradients.length];
}

export function ChannelBadge({
  name,
  size = "sm",
}: {
  name: string;
  size?: "sm" | "md";
}) {
  const initial = (name.trim()[0] || "Y").toUpperCase();
  const dim = size === "md" ? "w-9 h-9 text-sm" : "w-7 h-7 text-xs";
  return (
    <div
      className={`${dim} rounded-full bg-gradient-to-br ${channelGradient(
        name
      )} text-white font-bold flex items-center justify-center shrink-0 shadow-sm`}
      aria-hidden="true"
    >
      {initial}
    </div>
  );
}

export function VideoPlayerProvider({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const prevPathRef = useRef(pathname);

  const [playing, setPlaying] = useState<YoutubeVideo | null>(null);
  const [playlist, setPlaylist] = useState<YoutubeVideo[]>([]);
  const [isMiniPlayer, setIsMiniPlayer] = useState(false);
  const [sharingVideo, setSharingVideo] = useState<YoutubeVideo | null>(null);
  const [copiedId, setCopiedId] = useState<string | null>(null);

  // Document Picture-in-Picture OS window state
  const [pipContainer, setPipContainer] = useState<HTMLElement | null>(null);
  const pipWindowRef = useRef<Window | null>(null);

  // Draggable Mini-Player coordinates (offset from bottom-right)
  const [dragOffset, setDragOffset] = useState<{ x: number; y: number }>({
    x: 0,
    y: 0,
  });
  const isDraggingRef = useRef(false);
  const dragStartRef = useRef<{
    clientX: number;
    clientY: number;
    startX: number;
    startY: number;
  }>({ clientX: 0, clientY: 0, startX: 0, startY: 0 });

  // When user navigates to another page inside SocialHub (e.g. /explore -> /messages or /),
  // automatically switch Theater Modal to Floating Mini-Player so playback continues seamlessly.
  useEffect(() => {
    if (prevPathRef.current !== pathname) {
      prevPathRef.current = pathname;
      if (playing && !isMiniPlayer) {
        setIsMiniPlayer(true);
      }
    }
  }, [pathname, playing, isMiniPlayer]);

  // Also switch Theater Modal to Mini-Player when user switches to another browser tab
  useEffect(() => {
    if (!playing) return;
    const onVisibilityChange = () => {
      if (document.hidden && !isMiniPlayer) {
        setIsMiniPlayer(true);
      }
    };
    document.addEventListener("visibilitychange", onVisibilityChange);
    return () =>
      document.removeEventListener("visibilitychange", onVisibilityChange);
  }, [playing, isMiniPlayer]);

  const closePipWindow = useCallback(() => {
    if (pipWindowRef.current && !pipWindowRef.current.closed) {
      pipWindowRef.current.close();
    }
    pipWindowRef.current = null;
    setPipContainer(null);
  }, []);

  const openVideo = useCallback(
    (video: YoutubeVideo, list?: YoutubeVideo[], mini = false) => {
      setPlaying(video);
      if (list && list.length > 0) {
        setPlaylist(list);
      } else {
        setPlaylist((prev) =>
          prev.some((v) => v.id === video.id) ? prev : [video, ...prev]
        );
      }
      setIsMiniPlayer(mini);
    },
    []
  );

  const closeVideo = useCallback(() => {
    closePipWindow();
    setPlaying(null);
    setIsMiniPlayer(false);
    setDragOffset({ x: 0, y: 0 });
  }, [closePipWindow]);

  const updatePlaylist = useCallback((list: YoutubeVideo[]) => {
    setPlaylist(list);
  }, []);

  // Esc closes share modal or theater modal
  useEffect(() => {
    if (!playing && !sharingVideo) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        if (sharingVideo) {
          setSharingVideo(null);
        } else if (!isMiniPlayer && !pipContainer) {
          setIsMiniPlayer(true);
        }
      }
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [playing, isMiniPlayer, sharingVideo, pipContainer]);

  // Dragging handlers for Floating Mini-Player
  useEffect(() => {
    const onMouseMove = (e: MouseEvent) => {
      if (!isDraggingRef.current) return;
      const dx = e.clientX - dragStartRef.current.clientX;
      const dy = e.clientY - dragStartRef.current.clientY;
      const maxLeft = -(window.innerWidth - 340);
      const maxUp = -(window.innerHeight - 240);
      setDragOffset({
        x: Math.min(12, Math.max(maxLeft, dragStartRef.current.startX + dx)),
        y: Math.min(12, Math.max(maxUp, dragStartRef.current.startY + dy)),
      });
    };
    const onMouseUp = () => {
      isDraggingRef.current = false;
    };
    window.addEventListener("mousemove", onMouseMove);
    window.addEventListener("mouseup", onMouseUp);
    return () => {
      window.removeEventListener("mousemove", onMouseMove);
      window.removeEventListener("mouseup", onMouseUp);
    };
  }, []);

  const currentIndex = useMemo(
    () => (playing ? playlist.findIndex((v) => v.id === playing.id) : -1),
    [playing, playlist]
  );
  const hasPrev = currentIndex > 0;
  const hasNext = currentIndex >= 0 && currentIndex < playlist.length - 1;

  const playPrev = useCallback(() => {
    if (hasPrev) setPlaying(playlist[currentIndex - 1]);
  }, [hasPrev, playlist, currentIndex]);

  const playNext = useCallback(() => {
    if (hasNext) setPlaying(playlist[currentIndex + 1]);
  }, [hasNext, playlist, currentIndex]);

  const handleCopyLink = useCallback(async (video: YoutubeVideo) => {
    try {
      await navigator.clipboard.writeText(youtubeWatchUrl(video.id));
      setCopiedId(video.id);
      setTimeout(() => {
        setCopiedId((prev) => (prev === video.id ? null : prev));
      }, 2000);
    } catch {
      // Ignore clipboard permission errors
    }
  }, []);

  // Opens an OS-level Always-on-Top Picture-in-Picture window that stays visible
  // even when switching to other browser tabs or other desktop apps.
  const openExternalPip = useCallback(async () => {
    if (!playing) return;
    const embed = youtubeEmbedUrl(playing.id);
    if (!embed) return;

    if (pipWindowRef.current && !pipWindowRef.current.closed) {
      pipWindowRef.current.focus();
      return;
    }

    if (
      typeof window !== "undefined" &&
      window.documentPictureInPicture &&
      typeof window.documentPictureInPicture.requestWindow === "function"
    ) {
      try {
        const pipWin = await window.documentPictureInPicture.requestWindow({
          width: 420,
          height: 295,
        });
        pipWindowRef.current = pipWin;

        // Copy styles & dark mode class to the PiP window
        if (document.documentElement.classList.contains("dark")) {
          pipWin.document.documentElement.classList.add("dark");
        }
        Array.from(document.styleSheets).forEach((styleSheet) => {
          try {
            if (styleSheet.href) {
              const link = pipWin.document.createElement("link");
              link.rel = "stylesheet";
              link.href = styleSheet.href;
              pipWin.document.head.appendChild(link);
            } else if (styleSheet.cssRules) {
              const style = pipWin.document.createElement("style");
              Array.from(styleSheet.cssRules).forEach((rule) => {
                style.appendChild(pipWin.document.createTextNode(rule.cssText));
              });
              pipWin.document.head.appendChild(style);
            }
          } catch {
            // Ignore cross-origin stylesheet access errors
          }
        });

        pipWin.document.title = `Đang phát: ${playing.title}`;
        pipWin.document.body.style.margin = "0";
        pipWin.document.body.style.overflow = "hidden";
        pipWin.document.body.style.backgroundColor = "#0f172a";

        const container = pipWin.document.createElement("div");
        container.style.width = "100vw";
        container.style.height = "100vh";
        pipWin.document.body.appendChild(container);

        setIsMiniPlayer(true);
        setPipContainer(container);

        pipWin.addEventListener("pagehide", () => {
          pipWindowRef.current = null;
          setPipContainer(null);
        });
        return;
      } catch {
        // Fallback to popup window below
      }
    }

    // Fallback for browsers without Document PiP (Firefox / Safari): compact popup window
    // Opening the YouTube embed address directly gives error 153 as well, so the popup shows our /player page.
    const popup = window.open(
      playerPageUrl(playing.id),
      "SocialHubYoutubeMiniPlayer",
      "popup=yes,width=420,height=260,menubar=no,toolbar=no,location=no,status=no"
    );
    if (popup) {
      setIsMiniPlayer(true);
    }
  }, [playing]);

  const embed = playing ? youtubeEmbedUrl(playing.id) : null;

  const contextValue = useMemo<VideoPlayerContextValue>(
    () => ({
      playing,
      playlist,
      isMiniPlayer,
      isPipWindowOpen: Boolean(pipContainer),
      sharingVideo,
      openVideo,
      closeVideo,
      setIsMiniPlayer,
      setSharingVideo,
      updatePlaylist,
      openExternalPip,
    }),
    [
      playing,
      playlist,
      isMiniPlayer,
      pipContainer,
      sharingVideo,
      openVideo,
      closeVideo,
      updatePlaylist,
      openExternalPip,
    ]
  );

  return (
    <VideoPlayerContext.Provider value={contextValue}>
      {children}

      {/* When popped out into OS-level Document PiP Window */}
      {playing && embed && pipContainer && (
        <>
          {/* Subtle status pill inside the main tab */}
          <div className="fixed bottom-5 right-5 z-50 px-4 py-2.5 rounded-2xl bg-surface-light dark:bg-surface-dark border border-brand/40 shadow-xl flex items-center gap-3">
            <span className="w-2.5 h-2.5 rounded-full bg-brand animate-pulse shrink-0" />
            <div className="min-w-0 max-w-[200px]">
              <p className="text-xs font-bold text-appText-primary dark:text-appText-dark-primary truncate">
                Đang phát ở cửa sổ nổi
              </p>
              <p className="text-[11px] text-appText-secondary truncate">
                {playing.title}
              </p>
            </div>
            <button
              type="button"
              onClick={closePipWindow}
              className="px-2.5 py-1 rounded-lg bg-brand text-white text-[11px] font-semibold hover:opacity-90 shrink-0"
            >
              Đưa về trang
            </button>
          </div>

          {createPortal(
            <div className="w-screen h-screen flex flex-col bg-slate-950 text-white select-none overflow-hidden">
              <div className="px-3 py-1.5 bg-slate-900 flex items-center justify-between gap-2 border-b border-white/10 shrink-0">
                <p className="text-xs font-bold truncate flex-1">{playing.title}</p>
                <div className="flex items-center gap-1 shrink-0">
                  {hasPrev && (
                    <button aria-label="Video trước"
                      type="button"
                      onClick={playPrev}
                      className="p-1 rounded hover:bg-white/10 text-white/80 hover:text-white"
                      title="Video trước"
                    >
                      <SkipBack size={14} />
                    </button>
                  )}
                  {hasNext && (
                    <button aria-label="Video tiếp theo"
                      type="button"
                      onClick={playNext}
                      className="p-1 rounded hover:bg-white/10 text-white/80 hover:text-white"
                      title="Video tiếp theo"
                    >
                      <SkipForward size={14} />
                    </button>
                  )}
                  <button
                    type="button"
                    onClick={closePipWindow}
                    className="px-2 py-0.5 rounded bg-brand text-white text-[11px] font-semibold"
                    title="Đưa về lại tab SocialHub"
                  >
                    Thu về tab
                  </button>
                </div>
              </div>
              <div className="relative flex-1 bg-black">
                {/* Not the YouTube address itself: the PiP document has no real URL, so YouTube would answer
                    error 153. Our own /player page (same origin) embeds YouTube with a proper referrer. */}
                <iframe
                  key={playing.id}
                  src={playerPageUrl(playing.id)}
                  title={playing.title}
                  className="absolute inset-0 w-full h-full border-0"
                  allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
                  allowFullScreen
                />
              </div>
            </div>,
            pipContainer
          )}
        </>
      )}

      {/* Unified In-App Cinema Modal & Draggable Floating Mini-Player */}
      {playing && embed && !pipContainer && (
        <div
          className={
            isMiniPlayer
              ? "fixed bottom-20 md:bottom-5 right-4 md:right-5 z-50 w-80 sm:w-96"
              : "fixed inset-0 z-[60] bg-black/85 backdrop-blur-sm flex items-center justify-center p-2 sm:p-4 md:p-6"
          }
          style={
            isMiniPlayer
              ? {
                  transform: `translate3d(${dragOffset.x}px, ${dragOffset.y}px, 0)`,
                }
              : undefined
          }
          onClick={!isMiniPlayer ? closeVideo : undefined}
          role={isMiniPlayer ? "region" : "dialog"}
          aria-modal={!isMiniPlayer ? "true" : undefined}
          aria-label={playing.title}
        >
          <div
            className={
              isMiniPlayer
                ? "w-full rounded-2xl overflow-hidden bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark shadow-2xl flex flex-col"
                : "w-full max-w-6xl bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark rounded-2xl shadow-2xl overflow-hidden flex flex-col lg:flex-row max-h-[92vh]"
            }
            onClick={(e) => e.stopPropagation()}
          >
            {/* Left / Main Player Column */}
            <div className="flex-1 flex flex-col min-w-0 overflow-y-auto">
              {/* Mini-Player Draggable Top Bar */}
              {isMiniPlayer && (
                <div
                  onMouseDown={(e) => {
                    isDraggingRef.current = true;
                    dragStartRef.current = {
                      clientX: e.clientX,
                      clientY: e.clientY,
                      startX: dragOffset.x,
                      startY: dragOffset.y,
                    };
                  }}
                  className="px-3 py-2 bg-surface-muted dark:bg-surface-dark-muted flex items-center justify-between gap-2 border-b border-appBorder-light dark:border-appBorder-dark cursor-move select-none"
                >
                  <div className="flex items-center gap-1.5 min-w-0">
                    <GripHorizontal
                      size={14}
                      className="text-appText-secondary shrink-0"
                    />
                    <span className="w-2 h-2 rounded-full bg-brand animate-pulse shrink-0" />
                    <span className="text-[11px] font-bold text-appText-primary dark:text-appText-dark-primary truncate">
                      Trình phát nổi
                    </span>
                  </div>
                  <div
                    className="flex items-center gap-1 shrink-0"
                    onMouseDown={(e) => e.stopPropagation()}
                  >
                    {hasPrev && (
                      <button aria-label="Video trước"
                        type="button"
                        onClick={playPrev}
                        className="p-1.5 rounded-lg hover:bg-black/10 dark:hover:bg-white/10 text-appText-secondary hover:text-appText-primary transition"
                        title="Video trước"
                      >
                        <SkipBack size={13} />
                      </button>
                    )}
                    {hasNext && (
                      <button aria-label="Video tiếp theo"
                        type="button"
                        onClick={playNext}
                        className="p-1.5 rounded-lg hover:bg-black/10 dark:hover:bg-white/10 text-appText-secondary hover:text-appText-primary transition"
                        title="Video tiếp theo"
                      >
                        <SkipForward size={13} />
                      </button>
                    )}
                    <button aria-label="Tách cửa sổ nổi luôn hiện trên cùng (xem khi qua tab trình duyệt khác)"
                      type="button"
                      onClick={() => void openExternalPip()}
                      className="p-1.5 rounded-lg hover:bg-brand/15 text-appText-secondary hover:text-brand transition"
                      title="Tách cửa sổ nổi luôn hiện trên cùng (xem khi qua tab trình duyệt khác)"
                    >
                      <AppWindow size={14} />
                    </button>
                    <button aria-label="Phóng to rạp chiếu phim"
                      type="button"
                      onClick={() => setIsMiniPlayer(false)}
                      className="p-1.5 rounded-lg hover:bg-black/10 dark:hover:bg-white/10 text-appText-secondary hover:text-brand transition"
                      title="Phóng to rạp chiếu phim"
                    >
                      <Maximize2 size={13} />
                    </button>
                    <button aria-label="Đóng trình phát"
                      type="button"
                      onClick={closeVideo}
                      className="p-1.5 rounded-lg hover:bg-black/10 dark:hover:bg-white/10 text-appText-secondary hover:text-red-500 transition"
                      title="Đóng trình phát"
                    >
                      <X size={14} />
                    </button>
                  </div>
                </div>
              )}

              {/* Persistent 16:9 YouTube Iframe */}
              <div className="relative aspect-video bg-black w-full shrink-0">
                <iframe
                  src={embed}
                  title={playing.title}
                  className="absolute inset-0 w-full h-full"
                  allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
                  allowFullScreen
                  referrerPolicy="strict-origin-when-cross-origin"
                />
              </div>

              {/* Mini-Player Compact Footer OR Cinema Mode Full Details */}
              {isMiniPlayer ? (
                <div className="p-2.5 flex items-center justify-between gap-2">
                  <div
                    onClick={() => setIsMiniPlayer(false)}
                    className="min-w-0 flex-1 cursor-pointer"
                  >
                    <p className="text-xs font-bold text-appText-primary dark:text-appText-dark-primary truncate hover:text-brand transition">
                      {playing.title}
                    </p>
                    <p className="text-[11px] text-appText-secondary truncate">
                      {playing.channelTitle}
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={() => void openExternalPip()}
                    className="px-2.5 py-1.5 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-[11px] font-semibold text-appText-primary dark:text-appText-dark-primary transition shrink-0 flex items-center gap-1"
                    title="Tách ra cửa sổ nổi để xem khi chuyển sang tab trình duyệt khác"
                  >
                    <AppWindow size={13} />
                    <span>Tách cửa sổ</span>
                  </button>
                  <button aria-label="Gửi cho bạn bè"
                    type="button"
                    onClick={() => setSharingVideo(playing)}
                    className="p-2 rounded-xl bg-brand/10 text-brand hover:bg-brand hover:text-white transition shrink-0"
                    title="Gửi cho bạn bè"
                  >
                    <Send size={13} />
                  </button>
                </div>
              ) : (
                <div className="p-4 sm:p-5">
                  <div className="flex items-start justify-between gap-3">
                    <h2 className="text-base sm:text-lg font-bold text-appText-primary dark:text-appText-dark-primary line-clamp-2">
                      {playing.title}
                    </h2>
                    <button aria-label="Đóng"
                      type="button"
                      onClick={closeVideo}
                      className="lg:hidden p-2 rounded-full bg-surface-muted dark:bg-surface-dark-muted text-appText-secondary hover:text-appText-primary shrink-0"
                      title="Đóng"
                    >
                      <X size={18} />
                    </button>
                  </div>

                  <div className="mt-3 flex flex-wrap items-center justify-between gap-3 pt-3 border-t border-appBorder-light dark:border-appBorder-dark">
                    <div className="flex items-center gap-2.5 min-w-0">
                      <ChannelBadge name={playing.channelTitle} size="md" />
                      <div className="min-w-0">
                        <p className="text-sm font-bold text-appText-primary dark:text-appText-dark-primary truncate">
                          {playing.channelTitle}
                        </p>
                        <p className="text-xs text-appText-secondary">
                          {playing.publishedAt
                            ? timeAgo(playing.publishedAt)
                            : "YouTube Video"}
                        </p>
                      </div>
                    </div>

                    <div className="flex flex-wrap items-center gap-1.5">
                      <button aria-label="Video trước"
                        type="button"
                        onClick={playPrev}
                        disabled={!hasPrev}
                        className="p-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-appText-primary dark:text-appText-dark-primary disabled:opacity-40 transition"
                        title="Video trước"
                      >
                        <SkipBack size={16} />
                      </button>
                      <button aria-label="Video tiếp theo"
                        type="button"
                        onClick={playNext}
                        disabled={!hasNext}
                        className="p-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-appText-primary dark:text-appText-dark-primary disabled:opacity-40 transition"
                        title="Video tiếp theo"
                      >
                        <SkipForward size={16} />
                      </button>

                      <button
                        type="button"
                        onClick={() => setSharingVideo(playing)}
                        className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-brand text-white text-xs font-semibold hover:opacity-90 transition"
                      >
                        <Send size={14} />
                        <span>Gửi bạn bè</span>
                      </button>

                      <button
                        type="button"
                        onClick={() => void handleCopyLink(playing)}
                        className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-xs font-semibold text-appText-primary dark:text-appText-dark-primary transition"
                      >
                        {copiedId === playing.id ? (
                          <>
                            <Check size={14} className="text-emerald-500" />
                            <span>Đã chép link</span>
                          </>
                        ) : (
                          <>
                            <Link2 size={14} />
                            <span>Sao chép link</span>
                          </>
                        )}
                      </button>

                      <button
                        type="button"
                        onClick={() => setIsMiniPlayer(true)}
                        className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-xs font-semibold text-appText-primary dark:text-appText-dark-primary transition"
                        title="Thu nhỏ xuống góc màn hình (xem xuyên suốt mọi trang trong SocialHub)"
                      >
                        <PictureInPicture2 size={15} />
                        <span>Thu nhỏ</span>
                      </button>

                      <button
                        type="button"
                        onClick={() => void openExternalPip()}
                        className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-xs font-semibold text-appText-primary dark:text-appText-dark-primary transition"
                        title="Tách ra cửa sổ nổi luôn hiện trên cùng kể cả khi qua tab trình duyệt khác"
                      >
                        <AppWindow size={15} />
                        <span className="hidden sm:inline">Cửa sổ nổi</span>
                      </button>

                      <a aria-label="Mở trên YouTube"
                        href={youtubeWatchUrl(playing.id)}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="p-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-appText-secondary transition"
                        title="Mở trên YouTube"
                      >
                        <ExternalLink size={16} />
                      </a>
                    </div>
                  </div>
                </div>
              )}
            </div>

            {/* Right Column: Up Next Queue (Cinema Mode only) */}
            {!isMiniPlayer && (
              <div className="w-full lg:w-80 xl:w-96 border-t lg:border-t-0 lg:border-l border-appBorder-light dark:border-appBorder-dark flex flex-col bg-surface-muted/40 dark:bg-surface-dark-muted/20 max-h-[38vh] lg:max-h-none">
                <div className="px-4 py-3 border-b border-appBorder-light dark:border-appBorder-dark flex items-center justify-between shrink-0">
                  <div className="flex items-center gap-2">
                    <ListVideo size={17} className="text-brand" />
                    <span className="text-xs font-bold text-appText-primary dark:text-appText-dark-primary">
                      Danh sách phát tiếp theo
                    </span>
                    <span className="text-[11px] px-2 py-0.5 rounded-full bg-brand/10 text-brand font-semibold">
                      {playlist.length}
                    </span>
                  </div>
                  <button aria-label="Đóng trình phát"
                    type="button"
                    onClick={closeVideo}
                    className="hidden lg:inline-flex p-1.5 rounded-full hover:bg-surface-muted dark:hover:bg-surface-dark-muted text-appText-secondary hover:text-appText-primary transition"
                    title="Đóng trình phát"
                  >
                    <X size={18} />
                  </button>
                </div>

                <div className="flex-1 overflow-y-auto p-2.5 space-y-1.5">
                  {playlist.map((item, idx) => {
                    const active = item.id === playing.id;
                    return (
                      <button
                        key={item.id}
                        type="button"
                        onClick={() => setPlaying(item)}
                        className={`w-full text-left p-2 rounded-xl flex items-start gap-2.5 transition ${
                          active
                            ? "bg-brand/10 border border-brand/30"
                            : "hover:bg-surface-light dark:hover:bg-surface-dark border border-transparent"
                        }`}
                      >
                        <span className="text-[11px] font-bold text-appText-secondary w-4 text-center self-center shrink-0">
                          {active ? "▶" : idx + 1}
                        </span>
                        <div className="relative w-28 aspect-video rounded-lg overflow-hidden bg-black/20 shrink-0">
                          {item.thumbnailUrl && (
                            // eslint-disable-next-line @next/next/no-img-element
                            <img
                              src={item.thumbnailUrl}
                              alt=""
                              className="w-full h-full object-cover"
                              loading="lazy"
                            />
                          )}
                          {formatDuration(item.durationSeconds) && (
                            <span className="absolute bottom-1 right-1 px-1 py-0.2 rounded bg-black/80 text-white text-[9px] font-semibold">
                              {formatDuration(item.durationSeconds)}
                            </span>
                          )}
                        </div>
                        <div className="min-w-0 flex-1">
                          <p
                            className={`text-xs font-bold line-clamp-2 ${
                              active
                                ? "text-brand"
                                : "text-appText-primary dark:text-appText-dark-primary"
                            }`}
                          >
                            {item.title}
                          </p>
                          <p className="text-[11px] text-appText-secondary truncate mt-0.5">
                            {item.channelTitle}
                          </p>
                        </div>
                      </button>
                    );
                  })}
                </div>
              </div>
            )}
          </div>
        </div>
      )}

      {/* Share Video to Chat Modal */}
      {sharingVideo && (
        <ShareVideoToChatModal
          video={sharingVideo}
          onClose={() => setSharingVideo(null)}
        />
      )}
    </VideoPlayerContext.Provider>
  );
}

function ShareVideoToChatModal({
  video,
  onClose,
}: {
  video: YoutubeVideo;
  onClose: () => void;
}) {
  const [conversations, setConversations] = useState<Conversation[]>([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState("");
  const [note, setNote] = useState("");
  const [sendingId, setSendingId] = useState<string | null>(null);
  const [sentIds, setSentIds] = useState<Set<string>>(new Set());
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let active = true;
    setLoading(true);
    clientFetch<{ data: Conversation[] }>("conversations")
      .then((res) => {
        if (active) setConversations(res.data);
      })
      .catch(() => {
        if (active) setError("Không tải được danh sách trò chuyện.");
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return conversations;
    return conversations.filter(
      (c) =>
        c.participant.name.toLowerCase().includes(q) ||
        c.participant.username.toLowerCase().includes(q)
    );
  }, [conversations, search]);

  const handleSend = async (conv: Conversation) => {
    if (sendingId || sentIds.has(conv.id)) return;
    setSendingId(conv.id);
    setError(null);
    const messageText = buildVideoMessage(video.id, video.title, note);

    try {
      await clientFetch(`conversations/${conv.id}/messages`, {
        method: "POST",
        headers: { "Idempotency-Key": crypto.randomUUID() },
        body: JSON.stringify({ text: messageText }),
      });
      setSentIds((prev) => new Set(prev).add(conv.id));
    } catch {
      setError("Gửi tin nhắn thất bại, vui lòng thử lại.");
    } finally {
      setSendingId(null);
    }
  };

  return (
    <div
      className="fixed inset-0 z-[70] bg-black/70 backdrop-blur-sm flex items-center justify-center p-4"
      onClick={onClose}
      role="dialog"
      aria-modal="true"
      aria-label="Gửi video cho bạn bè"
    >
      <div
        className="w-full max-w-md bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark rounded-2xl shadow-2xl overflow-hidden flex flex-col max-h-[85vh]"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="px-4 py-3.5 border-b border-appBorder-light dark:border-appBorder-dark flex items-center justify-between">
          <h3 className="text-sm font-bold text-appText-primary dark:text-appText-dark-primary flex items-center gap-2">
            <Send size={16} className="text-brand" />
            <span>Gửi video cho bạn bè</span>
          </h3>
          <button aria-label="Đóng"
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-full hover:bg-surface-muted dark:hover:bg-surface-dark-muted text-appText-secondary"
          >
            <X size={16} />
          </button>
        </div>

        <div className="p-3.5 bg-surface-muted/50 dark:bg-surface-dark-muted/40 border-b border-appBorder-light dark:border-appBorder-dark flex items-center gap-3">
          {video.thumbnailUrl && (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={video.thumbnailUrl}
              alt=""
              className="w-20 aspect-video rounded-lg object-cover bg-black/20 shrink-0"
            />
          )}
          <div className="min-w-0 flex-1">
            <p className="text-xs font-bold text-appText-primary dark:text-appText-dark-primary line-clamp-2">
              {video.title}
            </p>
            <p className="text-[11px] text-appText-secondary truncate mt-0.5">
              {video.channelTitle}
            </p>
          </div>
        </div>

        <div className="p-3.5 space-y-2.5 border-b border-appBorder-light dark:border-appBorder-dark">
          <input
            type="text"
            value={note}
            onChange={(e) => setNote(e.target.value)}
            placeholder="Thêm lời nhắn kèm theo (tùy chọn)..."
            className="w-full px-3 py-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted border border-appBorder-light dark:border-appBorder-dark text-xs text-appText-primary dark:text-appText-dark-primary placeholder-appText-secondary outline-none focus:border-brand"
          />
          <div className="relative">
            <Search
              size={14}
              className="absolute left-3 top-1/2 -translate-y-1/2 text-appText-secondary"
            />
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Tìm người nhận..."
              className="w-full pl-8 pr-3 py-2 rounded-xl bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark text-xs text-appText-primary dark:text-appText-dark-primary placeholder-appText-secondary outline-none focus:border-brand"
            />
          </div>
        </div>

        {error && (
          <p className="px-4 py-2 text-xs text-red-500 bg-red-500/10">{error}</p>
        )}

        <div className="flex-1 overflow-y-auto p-2.5 space-y-1 min-h-[180px]">
          {loading ? (
            <div className="py-10 flex justify-center">
              <Loader2 className="w-6 h-6 text-brand animate-spin" />
            </div>
          ) : filtered.length === 0 ? (
            <p className="py-10 text-center text-xs text-appText-secondary">
              Không tìm thấy cuộc trò chuyện nào.
            </p>
          ) : (
            filtered.map((conv) => {
              const isSent = sentIds.has(conv.id);
              const isSending = sendingId === conv.id;
              return (
                <div
                  key={conv.id}
                  className="flex items-center justify-between gap-3 p-2 rounded-xl hover:bg-surface-muted dark:hover:bg-surface-dark-muted transition"
                >
                  <div className="flex items-center gap-2.5 min-w-0">
                    <UserAvatar
                      imageUrl={conv.participant.avatarUrl}
                      name={conv.participant.name}
                      size="sm"
                      isOnline={conv.participant.isOnline}
                    />
                    <div className="min-w-0">
                      <p className="text-xs font-bold text-appText-primary dark:text-appText-dark-primary truncate">
                        {conv.participant.name}
                      </p>
                      <p className="text-[11px] text-appText-secondary truncate">
                        @{conv.participant.username}
                      </p>
                    </div>
                  </div>
                  <button
                    type="button"
                    disabled={isSent || isSending}
                    onClick={() => void handleSend(conv)}
                    className={`px-3.5 py-1.5 rounded-full text-xs font-semibold transition shrink-0 ${
                      isSent
                        ? "bg-emerald-500/15 text-emerald-600 dark:text-emerald-400"
                        : "bg-brand text-white hover:opacity-90 disabled:opacity-50"
                    }`}
                  >
                    {isSending ? (
                      <Loader2 size={13} className="animate-spin" />
                    ) : isSent ? (
                      "Đã gửi"
                    ) : (
                      "Gửi"
                    )}
                  </button>
                </div>
              );
            })
          )}
        </div>
      </div>
    </div>
  );
}
