const GITHUB_API_LATEST_RELEASE =
  "https://api.github.com/repos/anglinb/StarBar/releases/latest";
const DMG_ASSET_PATTERN = /\.dmg$/i;

const textResponse = (body, status) =>
  new Response(body, {
    headers: {
      "cache-control": "no-store",
      "content-type": "text/plain; charset=utf-8",
      "x-robots-tag": "noindex",
    },
    status,
  });

const attachmentHeader = (name) => {
  const filename = String(name || "StarBar.dmg").replaceAll(/["\r\n]/g, "");
  return `attachment; filename="${filename}"`;
};

const chooseDownloadAsset = (release) => {
  const assets = Array.isArray(release.assets) ? release.assets : [];
  return assets.find(
    (asset) =>
      DMG_ASSET_PATTERN.test(asset.name ?? "") &&
      typeof asset.browser_download_url === "string",
  );
};

export const onRequestGet = async () => {
  const response = await fetch(GITHUB_API_LATEST_RELEASE, {
    headers: {
      accept: "application/vnd.github+json",
      "user-agent": "starbar.app dmg download",
    },
  });

  if (!response.ok) {
    return textResponse("The latest StarBar DMG is not available yet.", 503);
  }

  const release = await response.json();
  const asset = chooseDownloadAsset(release);

  if (!asset?.browser_download_url) {
    return textResponse("The latest StarBar release does not include a DMG.", 503);
  }

  const download = await fetch(asset.browser_download_url, {
    headers: {
      accept: "application/octet-stream",
      "user-agent": "starbar.app dmg download",
    },
  });

  if (!download.ok || !download.body) {
    return textResponse("The latest StarBar DMG could not be downloaded.", 503);
  }

  const headers = new Headers({
    "cache-control": "no-store",
    "content-disposition": attachmentHeader(asset.name),
    "content-type": asset.content_type || "application/x-apple-diskimage",
    "x-robots-tag": "noindex",
  });

  if (Number.isFinite(asset.size) && asset.size > 0) {
    headers.set("content-length", String(asset.size));
  }

  return new Response(download.body, {
    headers,
    status: 200,
  });
};
