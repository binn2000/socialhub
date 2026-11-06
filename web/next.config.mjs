const isProduction = process.env.NODE_ENV === "production";

// Report-Only first: the browser logs what it would block without breaking pages. Switch the header name to
// "Content-Security-Policy" once the console shows no violations. Next.js needs inline scripts and styles.
const contentSecurityPolicy = [
  "default-src 'self'",
  `script-src 'self' 'unsafe-inline'${isProduction ? "" : " 'unsafe-eval'"}`,
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: https: http://localhost:* http://127.0.0.1:*",
  "media-src 'self' blob: https: http://localhost:* http://127.0.0.1:*",
  "font-src 'self' data:",
  // The Video tab plays YouTube with its embedded player (privacy-enhanced domain).
  "frame-src 'self' https://www.youtube-nocookie.com",
  "connect-src 'self'",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
].join("; ");

// /player only holds the YouTube embed and is shown inside our own floating (Picture-in-Picture) window, so
// our own pages may frame it; everything else still cannot be framed at all.
const playerCsp = contentSecurityPolicy
  .replace("frame-ancestors 'none'", "frame-ancestors 'self'");

const securityHeaders = [
  { key: "Content-Security-Policy-Report-Only", value: contentSecurityPolicy },
  { key: "X-Content-Type-Options", value: "nosniff" },
  { key: "X-Frame-Options", value: "DENY" },
  { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
  { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
  ...(isProduction
    ? [{ key: "Strict-Transport-Security", value: "max-age=63072000; includeSubDomains" }]
    : []),
];

/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  poweredByHeader: false,
  async headers() {
    return [
      { source: "/((?!player/).*)", headers: securityHeaders },
      {
        source: "/player/:id",
        headers: securityHeaders.map((h) =>
          h.key === "Content-Security-Policy-Report-Only"
            ? { ...h, value: playerCsp }
            : h.key === "X-Frame-Options"
              ? { ...h, value: "SAMEORIGIN" }
              : h
        ),
      },
    ];
  },
  images: {
    remotePatterns: [
      {
        protocol: 'http',
        hostname: 'localhost',
      },
      {
        protocol: 'http',
        hostname: '127.0.0.1',
      },
      {
        protocol: 'https',
        hostname: '**',
      },
    ],
  },
};

export default nextConfig;
