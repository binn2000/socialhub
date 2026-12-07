"use client";

import React, { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  Search,
  X,
  Loader2,
  AlertCircle,
  PlayCircle,
  Share2,
  Link2,
  Check,
  Maximize2,
  Flame,
  Sparkles,
  AppWindow,
} from "lucide-react";
import { clientFetch } from "@/lib/client-api";
import { ApiRequestError } from "@/lib/errors";
import { timeAgo } from "@/lib/time-ago";
import {
  formatDuration,
  youtubeWatchUrl,
  YOUTUBE_CATEGORIES,
  type YoutubeVideo,
} from "@/lib/youtube";
import {
  useVideoPlayer,
  ChannelBadge,
} from "@/context/VideoPlayerContext";

interface VideoPage {
  data: YoutubeVideo[];
  meta: { nextCursor: string | null; hasMore: boolean };
}

/** The "Video" tab: search YouTube through our server and watch with YouTube's embedded player. */
export function YoutubeVideos() {
  const {
    playing,
    isMiniPlayer,
    openVideo,
    setIsMiniPlayer,
    setSharingVideo,
    updatePlaylist,
    openExternalPip,
  } = useVideoPlayer();

  const [query, setQuery] = useState("");
  const [activeCategory, setActiveCategory] = useState<string>("all");
  const [videos, setVideos] = useState<YoutubeVideo[]>([]);
  const [nextCursor, setNextCursor] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadingMore, setLoadingMore] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [copiedId, setCopiedId] = useState<string | null>(null);

  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  // Answers can arrive out of order while typing; only the newest request may update the list.
  const requestId = useRef(0);

  // Horizontal category drag-to-scroll refs
  const chipsRef = useRef<HTMLDivElement | null>(null);
  const isDraggingChips = useRef(false);
  const dragStartX = useRef(0);
  const dragScrollLeft = useRef(0);
  const hasDraggedChips = useRef(false);

  const effectiveSearchQuery = useMemo(() => {
    if (query.trim()) return query.trim();
    const cat = YOUTUBE_CATEGORIES.find((c) => c.id === activeCategory);
    return cat ? cat.query : "";
  }, [query, activeCategory]);

  const load = useCallback(
    async (text: string, cursor?: string | null) => {
      const id = ++requestId.current;
      if (cursor) setLoadingMore(true);
      else setLoading(true);
      setError(null);
      try {
        const res = await clientFetch<VideoPage>("videos/search", {
          params: { q: text.trim() || undefined, cursor: cursor || undefined },
        });
        if (id !== requestId.current) return;
        setVideos((prev) => {
          const nextList = cursor ? [...prev, ...res.data] : res.data;
          updatePlaylist(nextList);
          return nextList;
        });
        setNextCursor(res.meta.nextCursor);
      } catch (e) {
        if (id !== requestId.current) return;
        setError(
          e instanceof ApiRequestError && e.code === "video_unavailable"
            ? "Hiện chưa tìm được video (YouTube chưa sẵn sàng hoặc đã hết hạn mức hôm nay). Thử lại sau nhé."
            : "Không tải được video, vui lòng thử lại."
        );
      } finally {
        if (id === requestId.current) {
          setLoading(false);
          setLoadingMore(false);
        }
      }
    },
    [updatePlaylist]
  );

  useEffect(() => {
    void load("");
    return () => {
      if (timer.current) clearTimeout(timer.current);
    };
  }, [load]);

  const onChange = (text: string) => {
    setQuery(text);
    if (text.trim()) {
      setActiveCategory("all");
    }
    if (timer.current) clearTimeout(timer.current);
    // 600 ms: a YouTube search costs 100 of the 10,000 free daily units.
    timer.current = setTimeout(() => void load(text), 600);
  };

  const handleSelectCategory = (catId: string, catQuery: string) => {
    if (hasDraggedChips.current) return;
    setActiveCategory(catId);
    setQuery("");
    if (timer.current) clearTimeout(timer.current);
    void load(catQuery);
  };

  const handleOpenVideo = (video: YoutubeVideo) => {
    openVideo(video, videos, false);
  };

  const handleCopyLink = async (video: YoutubeVideo, e?: React.MouseEvent) => {
    e?.stopPropagation();
    const url = youtubeWatchUrl(video.id);
    try {
      await navigator.clipboard.writeText(url);
      setCopiedId(video.id);
      setTimeout(() => {
        setCopiedId((prev) => (prev === video.id ? null : prev));
      }, 2000);
    } catch {
      // Ignore clipboard errors
    }
  };

  const isDefaultTrending = !query.trim() && activeCategory === "all";
  const heroVideo = isDefaultTrending && videos.length > 0 ? videos[0] : null;
  const gridVideos = heroVideo ? videos.slice(1) : videos;

  return (
    <div>
      {/* Search Input */}
      <div className="relative mb-3.5">
        <Search
          size={18}
          className="absolute left-4 top-1/2 -translate-y-1/2 text-appText-secondary"
        />
        <input
          type="text"
          value={query}
          onChange={(e) => onChange(e.target.value)}
          placeholder="Tìm video, bài hát, kênh trên YouTube..."
          className="w-full pl-11 pr-10 py-3 rounded-2xl bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark focus:border-brand focus:ring-2 focus:ring-brand/20 text-sm text-appText-primary dark:text-appText-dark-primary placeholder-appText-secondary outline-none transition shadow-sm"
        />
        {query && (
          <button aria-label="Xóa tìm kiếm"
            type="button"
            onClick={() => onChange("")}
            className="absolute right-3.5 top-1/2 -translate-y-1/2 p-1 text-appText-secondary hover:text-appText-primary rounded-full transition"
            title="Xóa tìm kiếm"
          >
            <X size={16} />
          </button>
        )}
      </div>

      {/* Category Filter Chips (Horizontal scrollable + mouse drag) */}
      <div
        ref={chipsRef}
        onWheel={(e) => {
          if (chipsRef.current && e.deltaY !== 0) {
            chipsRef.current.scrollLeft += e.deltaY;
          }
        }}
        onMouseDown={(e) => {
          if (!chipsRef.current) return;
          isDraggingChips.current = true;
          hasDraggedChips.current = false;
          dragStartX.current = e.pageX - chipsRef.current.offsetLeft;
          dragScrollLeft.current = chipsRef.current.scrollLeft;
        }}
        onMouseMove={(e) => {
          if (!isDraggingChips.current || !chipsRef.current) return;
          const x = e.pageX - chipsRef.current.offsetLeft;
          const walk = x - dragStartX.current;
          if (Math.abs(walk) > 5) {
            hasDraggedChips.current = true;
          }
          chipsRef.current.scrollLeft = dragScrollLeft.current - walk;
        }}
        onMouseUp={() => {
          isDraggingChips.current = false;
        }}
        onMouseLeave={() => {
          isDraggingChips.current = false;
        }}
        className="flex items-center gap-2 overflow-x-auto no-scrollbar pb-2 mb-4 select-none cursor-grab active:cursor-grabbing"
      >
        {YOUTUBE_CATEGORIES.map((cat) => {
          const isSelected = !query.trim() && activeCategory === cat.id;
          return (
            <button
              key={cat.id}
              type="button"
              onClick={() => handleSelectCategory(cat.id, cat.query)}
              className={`px-3.5 py-1.5 rounded-full text-xs font-semibold whitespace-nowrap transition-all shrink-0 ${
                isSelected
                  ? "bg-brand text-white shadow-sm scale-[1.02]"
                  : "bg-surface-light dark:bg-surface-dark text-appText-secondary hover:text-appText-primary dark:hover:text-appText-dark-primary border border-appBorder-light dark:border-appBorder-dark hover:border-brand/40"
              }`}
            >
              {cat.label}
            </button>
          );
        })}
      </div>

      {!query.trim() && !loading && !error && (
        <div className="flex items-center justify-between mb-3">
          <p className="text-xs font-semibold text-appText-secondary flex items-center gap-1.5">
            <Flame size={14} className="text-orange-500" />
            <span>
              {activeCategory === "all"
                ? "Video đang thịnh hành"
                : `Chủ đề: ${YOUTUBE_CATEGORIES.find((c) => c.id === activeCategory)?.label ?? ""}`}
            </span>
          </p>
          {playing && isMiniPlayer && (
            <div className="flex items-center gap-3">
              <button
                type="button"
                onClick={() => void openExternalPip()}
                className="text-xs font-semibold text-appText-secondary hover:text-brand flex items-center gap-1"
                title="Tách cửa sổ nổi luôn hiện trên cùng khi qua tab khác"
              >
                <AppWindow size={13} />
                <span>Cửa sổ nổi</span>
              </button>
              <button
                type="button"
                onClick={() => setIsMiniPlayer(false)}
                className="text-xs font-semibold text-brand hover:underline flex items-center gap-1"
              >
                <Maximize2 size={12} />
                <span>Mở rộng trình phát</span>
              </button>
            </div>
          )}
        </div>
      )}

      {loading ? (
        <div className="py-16 flex flex-col items-center">
          <Loader2 className="w-8 h-8 text-brand animate-spin mb-3" />
          <p className="text-xs text-appText-secondary">Đang tải video...</p>
        </div>
      ) : error ? (
        <div className="py-12 text-center bg-surface-light dark:bg-surface-dark rounded-2xl border border-appBorder-light dark:border-appBorder-dark p-6">
          <AlertCircle
            size={36}
            className="mx-auto mb-3 text-red-500 opacity-80"
          />
          <p className="text-xs text-appText-secondary max-w-sm mx-auto mb-3">
            {error}
          </p>
          <button
            type="button"
            onClick={() => void load(effectiveSearchQuery)}
            className="px-4 py-2 rounded-full bg-brand text-white text-xs font-semibold hover:opacity-90"
          >
            Thử lại
          </button>
        </div>
      ) : videos.length === 0 ? (
        <div className="py-16 text-center text-xs text-appText-secondary">
          Không tìm thấy video nào cho &ldquo;
          {query || effectiveSearchQuery}&rdquo;.
        </div>
      ) : (
        <>
          {/* Featured #1 Trending Hero Banner */}
          {heroVideo && (
            <div
              onClick={() => handleOpenVideo(heroVideo)}
              role="button"
              tabIndex={0}
              onKeyDown={(e) => {
                if (e.key === "Enter" || e.key === " ") {
                  e.preventDefault();
                  handleOpenVideo(heroVideo);
                }
              }}
              className="group relative mb-5 rounded-2xl overflow-hidden bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark shadow-sm hover:shadow-card-hover transition cursor-pointer"
            >
              <div className="grid grid-cols-1 md:grid-cols-12">
                <div className="relative aspect-video md:col-span-7 bg-black/20 overflow-hidden">
                  {heroVideo.thumbnailUrl && (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img
                      src={heroVideo.thumbnailUrl}
                      alt=""
                      className="w-full h-full object-cover group-hover:scale-105 transition duration-500"
                    />
                  )}
                  <div className="absolute inset-0 bg-gradient-to-t from-black/70 via-black/15 to-transparent flex items-center justify-center">
                    <div className="w-14 h-14 rounded-full bg-brand/90 text-white flex items-center justify-center shadow-lg group-hover:scale-110 transition">
                      <PlayCircle className="w-8 h-8" />
                    </div>
                  </div>
                  <div className="absolute top-3 left-3 inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-gradient-to-r from-orange-500 to-rose-500 text-white text-[11px] font-bold shadow">
                    <Sparkles size={12} />
                    <span>#1 Thịnh hành</span>
                  </div>
                  {formatDuration(heroVideo.durationSeconds) && (
                    <span className="absolute bottom-3 right-3 px-2 py-0.5 rounded-md bg-black/80 text-white text-xs font-semibold">
                      {formatDuration(heroVideo.durationSeconds)}
                    </span>
                  )}
                </div>

                <div className="p-4 sm:p-5 md:col-span-5 flex flex-col justify-between">
                  <div>
                    <div className="flex items-center gap-2.5 mb-2.5">
                      <ChannelBadge name={heroVideo.channelTitle} size="md" />
                      <div className="min-w-0">
                        <p className="text-xs font-bold text-appText-primary dark:text-appText-dark-primary truncate">
                          {heroVideo.channelTitle}
                        </p>
                        {heroVideo.publishedAt && (
                          <p className="text-[11px] text-appText-secondary">
                            {timeAgo(heroVideo.publishedAt)}
                          </p>
                        )}
                      </div>
                    </div>
                    <h3 className="text-base sm:text-lg font-bold text-appText-primary dark:text-appText-dark-primary line-clamp-3 group-hover:text-brand transition">
                      {heroVideo.title}
                    </h3>
                  </div>

                  <div className="flex items-center gap-2 mt-4 pt-3 border-t border-appBorder-light dark:border-appBorder-dark">
                    <span className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-brand text-white text-xs font-semibold">
                      <PlayCircle size={15} />
                      <span>Xem ngay</span>
                    </span>
                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        setSharingVideo(heroVideo);
                      }}
                      className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-xs font-semibold text-appText-primary dark:text-appText-dark-primary transition"
                      title="Gửi video này cho bạn bè"
                    >
                      <Share2 size={14} />
                      <span>Gửi bạn bè</span>
                    </button>
                    <button
                      type="button"
                      onClick={(e) => void handleCopyLink(heroVideo, e)}
                      className="p-2 rounded-xl bg-surface-muted dark:bg-surface-dark-muted hover:bg-brand/10 hover:text-brand text-appText-secondary transition ml-auto"
                      title="Sao chép liên kết video"
                    >
                      {copiedId === heroVideo.id ? (
                        <Check size={15} className="text-emerald-500" />
                      ) : (
                        <Link2 size={15} />
                      )}
                    </button>
                  </div>
                </div>
              </div>
            </div>
          )}

          {/* Video Cards Grid */}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            {gridVideos.map((v) => {
              const isCurrentPlaying = playing?.id === v.id;
              return (
                <div
                  key={v.id}
                  onClick={() => handleOpenVideo(v)}
                  role="button"
                  tabIndex={0}
                  onKeyDown={(e) => {
                    if (e.key === "Enter" || e.key === " ") {
                      e.preventDefault();
                      handleOpenVideo(v);
                    }
                  }}
                  className={`group text-left bg-surface-light dark:bg-surface-dark rounded-2xl border overflow-hidden hover:shadow-card-hover transition cursor-pointer flex flex-col ${
                    isCurrentPlaying
                      ? "border-brand ring-2 ring-brand/20"
                      : "border-appBorder-light dark:border-appBorder-dark"
                  }`}
                >
                  <div className="relative aspect-video bg-black/10 overflow-hidden">
                    {v.thumbnailUrl && (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img
                        src={v.thumbnailUrl}
                        alt=""
                        className="w-full h-full object-cover group-hover:scale-105 transition duration-300"
                        loading="lazy"
                      />
                    )}
                    <span className="absolute inset-0 flex items-center justify-center bg-black/0 group-hover:bg-black/30 transition">
                      <PlayCircle className="w-12 h-12 text-white opacity-0 group-hover:opacity-100 drop-shadow-lg scale-90 group-hover:scale-100 transition" />
                    </span>
                    {isCurrentPlaying && (
                      <span className="absolute top-2 left-2 px-2 py-0.5 rounded-full bg-brand text-white text-[10px] font-bold shadow">
                        Đang phát
                      </span>
                    )}
                    {formatDuration(v.durationSeconds) && (
                      <span className="absolute bottom-2 right-2 px-1.5 py-0.5 rounded bg-black/80 text-white text-[11px] font-semibold">
                        {formatDuration(v.durationSeconds)}
                      </span>
                    )}
                  </div>

                  <div className="p-3.5 flex items-start gap-3 flex-1">
                    <ChannelBadge name={v.channelTitle} />
                    <div className="min-w-0 flex-1">
                      <h3 className="text-sm font-bold text-appText-primary dark:text-appText-dark-primary line-clamp-2 group-hover:text-brand transition">
                        {v.title}
                      </h3>
                      <p className="text-xs text-appText-secondary mt-1 truncate">
                        {v.channelTitle}
                        {v.publishedAt ? ` · ${timeAgo(v.publishedAt)}` : ""}
                      </p>
                    </div>
                    <div className="flex items-center gap-1 shrink-0 opacity-80 group-hover:opacity-100">
                      <button aria-label="Gửi cho bạn bè"
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          setSharingVideo(v);
                        }}
                        className="p-1.5 rounded-full hover:bg-surface-muted dark:hover:bg-surface-dark-muted text-appText-secondary hover:text-brand transition"
                        title="Gửi cho bạn bè"
                      >
                        <Share2 size={14} />
                      </button>
                      <button
                        type="button"
                        onClick={(e) => void handleCopyLink(v, e)}
                        className="p-1.5 rounded-full hover:bg-surface-muted dark:hover:bg-surface-dark-muted text-appText-secondary hover:text-brand transition"
                        title="Sao chép liên kết"
                      >
                        {copiedId === v.id ? (
                          <Check size={14} className="text-emerald-500" />
                        ) : (
                          <Link2 size={14} />
                        )}
                      </button>
                    </div>
                  </div>
                </div>
              );
            })}
          </div>

          {nextCursor && (
            <div className="pt-5 text-center">
              <button
                type="button"
                onClick={() => void load(effectiveSearchQuery, nextCursor)}
                disabled={loadingMore}
                className="inline-flex items-center gap-2 px-6 py-2.5 rounded-full bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark hover:bg-surface-muted dark:hover:bg-surface-dark-muted text-xs font-semibold text-appText-primary dark:text-appText-dark-primary transition active:scale-95 disabled:opacity-50"
              >
                {loadingMore && <Loader2 size={14} className="animate-spin" />}
                <span>Tải thêm video</span>
              </button>
            </div>
          )}
        </>
      )}
    </div>
  );
}
