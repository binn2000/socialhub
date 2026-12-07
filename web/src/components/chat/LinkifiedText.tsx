import React from "react";
import { splitLinks } from "@/lib/linkify";

/** Message text in which http(s) addresses can be clicked (they open in a new tab). */
export function LinkifiedText({ text, className = "" }: { text: string; className?: string }) {
  return (
    <>
      {splitLinks(text).map((part, i) =>
        part.type === "link" ? (
          <a
            key={i}
            href={part.href}
            target="_blank"
            rel="noopener noreferrer nofollow"
            className={`underline underline-offset-2 hover:opacity-80 ${className}`}
          >
            {part.value}
          </a>
        ) : (
          <React.Fragment key={i}>{part.value}</React.Fragment>
        )
      )}
    </>
  );
}
