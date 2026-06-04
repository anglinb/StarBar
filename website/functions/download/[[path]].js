export const onRequest = () =>
  new Response("Not found", {
    headers: {
      "cache-control": "no-store",
      "content-type": "text/plain; charset=utf-8",
      "x-robots-tag": "noindex",
    },
    status: 404,
  });
