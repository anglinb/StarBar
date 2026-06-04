import { HttpApi, OpenApi } from "@effect/platform"
import { LicensesGroup } from "./groups/licenses"

export const Api = HttpApi.make("StarBarLicenseApi")
  .add(LicensesGroup)
  .annotate(OpenApi.Title, "StarBar License API")
  .annotate(
    OpenApi.Description,
    "Cloudflare Worker API for StarBar license fulfillment and activation."
  )
  .annotate(OpenApi.Version, "1.0.0")
  .annotate(OpenApi.Servers, [{ url: "https://license.starbar.app" }])
