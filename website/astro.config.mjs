// @ts-check
import { defineConfig } from "astro/config";

export default defineConfig({
  site: "https://starbar.app",
  output: "static",
  trailingSlash: "ignore",
  build: {
    format: "directory",
    inlineStylesheets: "always",
  },
});
