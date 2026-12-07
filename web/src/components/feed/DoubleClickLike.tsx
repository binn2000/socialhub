"use client";

import React, { useEffect, useRef, useState } from "react";
import { Heart } from "lucide-react";

interface DoubleClickLikeProps {
  children: React.ReactNode;
  isLiked: boolean;
  onLike: () => void;
  /** Called first on every double click, e.g. to cancel a pending single-click action. */
  onDouble?: () => void;
  className?: string;
}

/**
 * Double click (or double tap) likes the post and a heart pops where the pointer was. It never un-likes,
 * and the like button stays the way to like with the keyboard or a screen reader.
 */
export function DoubleClickLike({ children, isLiked, onLike, onDouble, className = "" }: DoubleClickLikeProps) {
  const [burst, setBurst] = useState<{ x: number; y: number; id: number } | null>(null);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => () => {
    if (timer.current) clearTimeout(timer.current);
  }, []);

  const handleDoubleClick = (e: React.MouseEvent<HTMLDivElement>) => {
    onDouble?.();
    const rect = e.currentTarget.getBoundingClientRect();
    if (!isLiked) onLike();
    setBurst({ x: e.clientX - rect.left, y: e.clientY - rect.top, id: Date.now() });
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(() => setBurst(null), 700);
  };

  return (
    <div className={`relative ${className}`} onDoubleClick={handleDoubleClick}>
      {children}
      {burst && (
        <Heart
          key={burst.id}
          aria-hidden="true"
          className="absolute w-20 h-20 text-like fill-like pointer-events-none animate-like-pop drop-shadow-lg"
          style={{ left: burst.x - 40, top: burst.y - 40 }}
        />
      )}
    </div>
  );
}
