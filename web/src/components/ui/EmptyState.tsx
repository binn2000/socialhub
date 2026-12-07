import React from "react";
import Link from "next/link";
import type { LucideIcon } from "lucide-react";

interface EmptyStateProps {
  icon: LucideIcon;
  title: string;
  message?: string;
  /** What to do about it: a link button (e.g. "Tìm bạn bè"). */
  action?: { label: string; href: string };
  /** Smaller, for use inside a list or a sidebar. */
  compact?: boolean;
  className?: string;
}

/** An empty list, said kindly: what is missing, what to do, and a button for it. */
export function EmptyState({ icon: Icon, title, message, action, compact = false, className = "" }: EmptyStateProps) {
  return (
    <div className={`text-center px-4 ${compact ? "py-10" : "py-16"} ${className}`}>
      <Icon
        className={`${compact ? "w-10 h-10" : "w-12 h-12"} text-appText-secondary/60 dark:text-appText-dark-secondary/50 mx-auto mb-3`}
        aria-hidden="true"
      />
      <h3 className="text-base font-semibold text-appText-primary dark:text-appText-dark-primary">{title}</h3>
      {message && (
        <p className="text-xs text-appText-secondary dark:text-appText-dark-secondary mt-1 max-w-sm mx-auto">{message}</p>
      )}
      {action && (
        <Link
          href={action.href}
          className="inline-flex items-center mt-4 px-4 py-2 rounded-xl bg-brand text-white text-sm font-semibold hover:bg-brand-hover transition"
        >
          {action.label}
        </Link>
      )}
    </div>
  );
}
