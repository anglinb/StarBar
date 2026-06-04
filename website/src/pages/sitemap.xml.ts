import type { APIRoute } from "astro";
import { allSitemapPaths } from "../data/seoPages";

export const GET: APIRoute = ({ site }) => {
  const origin = site ?? new URL("https://starbar.app");
  const urls = allSitemapPaths.map((path) => new URL(path, origin).toString());

  return new Response(
    `<?xml version="1.0" encoding="UTF-8"?>\n` +
      `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n` +
      urls.map((url) => `  <url><loc>${url}</loc></url>`).join("\n") +
      `\n</urlset>\n`,
    {
      headers: {
        "Content-Type": "application/xml; charset=utf-8",
      },
    },
  );
};
