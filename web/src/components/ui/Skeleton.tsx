import React from "react";

const block = "bg-surface-muted dark:bg-surface-dark-muted rounded";

/** A grey placeholder box. The pulse is switched off for people who asked for less motion (globals.css). */
export function SkeletonBox({ className = "" }: { className?: string }) {
  return <div className={`${block} ${className}`} aria-hidden="true" />;
}

/** Wraps placeholders: one "Đang tải" for screen readers, nothing else. */
function Loading({ label, children, className = "" }: { label: string; children: React.ReactNode; className?: string }) {
  return (
    <div role="status" aria-live="polite" aria-busy="true" className={`animate-pulse ${className}`}>
      <span className="sr-only">{label}</span>
      {children}
    </div>
  );
}

const card =
  "rounded-2xl bg-surface-light dark:bg-surface-dark border border-appBorder-light dark:border-appBorder-dark shadow-card";

/** The shape of a post card: header, two text lines and (every other card) a picture. */
export function PostSkeleton({ withMedia = true }: { withMedia?: boolean }) {
  return (
    <div className={`${card} p-4`} aria-hidden="true">
      <div className="flex items-center gap-3 mb-4">
        <SkeletonBox className="w-10 h-10 rounded-full" />
        <div className="flex-1 space-y-2">
          <SkeletonBox className="h-3.5 w-32" />
          <SkeletonBox className="h-3 w-20" />
        </div>
      </div>
      <div className="space-y-2">
        <SkeletonBox className="h-3.5 w-full" />
        <SkeletonBox className="h-3.5 w-3/5" />
      </div>
      {withMedia && <SkeletonBox className="h-48 w-full mt-4 rounded-xl" />}
    </div>
  );
}

export function PostListSkeleton({ count = 3, label = "Đang tải bài viết" }: { count?: number; label?: string }) {
  return (
    <Loading label={label} className="space-y-4">
      {Array.from({ length: count }).map((_, i) => (
        <PostSkeleton key={i} withMedia={i % 2 === 0} />
      ))}
    </Loading>
  );
}

/** One row of a list: avatar and two lines (conversations, notifications, friends). */
export function RowSkeleton() {
  return (
    <div className="flex items-center gap-3 px-3 py-2.5" aria-hidden="true">
      <SkeletonBox className="w-11 h-11 rounded-full shrink-0" />
      <div className="flex-1 space-y-2">
        <SkeletonBox className="h-3.5 w-1/3" />
        <SkeletonBox className="h-3 w-4/5" />
      </div>
    </div>
  );
}

export function RowListSkeleton({ count = 6, label = "Đang tải" }: { count?: number; label?: string }) {
  return (
    <Loading label={label}>
      {Array.from({ length: count }).map((_, i) => (
        <RowSkeleton key={i} />
      ))}
    </Loading>
  );
}

/** Chat bubbles, alternating sides. */
export function MessagesSkeleton() {
  const rows = [
    { mine: false, w: "w-48" },
    { mine: false, w: "w-64" },
    { mine: true, w: "w-40" },
    { mine: false, w: "w-56" },
    { mine: true, w: "w-52" },
  ];
  return (
    <Loading label="Đang tải tin nhắn" className="px-4 py-4 space-y-3">
      {rows.map((r, i) => (
        <div key={i} className={`flex ${r.mine ? "justify-end" : "justify-start"}`} aria-hidden="true">
          <SkeletonBox className={`h-9 ${r.w} rounded-2xl`} />
        </div>
      ))}
    </Loading>
  );
}

/** Square tiles for the Explore grid. */
export function GridSkeleton({ count = 6 }: { count?: number }) {
  return (
    <Loading label="Đang tải" className="grid grid-cols-2 sm:grid-cols-3 gap-3">
      {Array.from({ length: count }).map((_, i) => (
        <SkeletonBox key={i} className="aspect-square rounded-2xl" />
      ))}
    </Loading>
  );
}
