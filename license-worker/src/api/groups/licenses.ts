import { HttpApiEndpoint, HttpApiGroup, OpenApi } from "@effect/platform"
import {
  ActivationLimitExceeded,
  BadRequest,
  InternalServerError,
  LicenseNotFound,
  LicenseUnavailable,
  Unauthorized,
} from "../errors"
import * as License from "../schemas/License"

export const LicensesGroup = HttpApiGroup.make("licenses")
  .annotate(OpenApi.Title, "Licenses")
  .annotate(
    OpenApi.Description,
    "StarBar license status, activation, and post-purchase fulfillment."
  )
  .add(
    HttpApiEndpoint.post("status", "/status")
      .setPayload(License.LicenseDeviceRequest)
      .addSuccess(License.LicenseStatusResponse)
      .addError(BadRequest)
      .addError(LicenseNotFound)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Check license status for a device")
  )
  .add(
    HttpApiEndpoint.post("activate", "/activate")
      .setPayload(License.LicenseDeviceRequest)
      .addSuccess(License.LicenseActivationResponse)
      .addError(BadRequest)
      .addError(LicenseNotFound)
      .addError(LicenseUnavailable)
      .addError(ActivationLimitExceeded)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Bind a license to the current device")
  )
  .add(
    HttpApiEndpoint.post("transferActivation", "/transfer-activation")
      .setPayload(License.LicenseDeviceRequest)
      .addSuccess(License.LicenseActivationResponse)
      .addError(BadRequest)
      .addError(LicenseNotFound)
      .addError(LicenseUnavailable)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Move a license activation to the current device")
  )
  .add(
    HttpApiEndpoint.post("manage", "/manage")
      .setPayload(License.LicenseDeviceRequest)
      .addSuccess(License.CreateManageSessionResponse)
      .addError(BadRequest)
      .addError(LicenseNotFound)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Create a Stripe billing portal session")
  )
  .add(
    HttpApiEndpoint.post("createCheckoutSession", "/checkout-session")
      .setPayload(License.CreateCheckoutSessionRequest)
      .addSuccess(License.CreateCheckoutSessionResponse)
      .addError(BadRequest)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Create a Stripe Checkout Session")
  )
  .add(
    HttpApiEndpoint.post("postPurchase", "/post-purchase")
      .setPayload(License.PostPurchaseRequest)
      .addSuccess(License.PostPurchaseResponse)
      .addError(BadRequest)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Fulfill a Stripe Checkout purchase")
  )
  .add(
    HttpApiEndpoint.post("forgotLicense", "/forgot-license")
      .setPayload(License.ForgotLicenseRequest)
      .addSuccess(License.ForgotLicenseResponse)
      .addError(BadRequest)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Send a license recovery email")
  )
  .add(
    HttpApiEndpoint.post("submitFeedback", "/feedback")
      .setPayload(License.FeedbackRequest)
      .addSuccess(License.FeedbackResponse)
      .addError(BadRequest)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Submit StarBar app feedback")
  )
  .add(
    HttpApiEndpoint.post("grantLicense", "/grant-license")
      .setHeaders(License.GrantLicenseHeaders)
      .setPayload(License.GrantLicenseRequest)
      .addSuccess(License.GrantLicenseResponse)
      .addError(BadRequest)
      .addError(Unauthorized)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Create a standalone granted license")
  )
  .add(
    HttpApiEndpoint.get("adminLicenses", "/admin/licenses")
      .setHeaders(License.GrantLicenseHeaders)
      .addSuccess(License.AdminLicensesResponse)
      .addError(Unauthorized)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "List license purchases and activations for admins")
  )
  .add(
    HttpApiEndpoint.get("adminFeedback", "/admin/feedback")
      .setHeaders(License.GrantLicenseHeaders)
      .addSuccess(License.AdminFeedbackResponse)
      .addError(Unauthorized)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "List StarBar app feedback for admins")
  )
  .add(
    HttpApiEndpoint.post("retryActivationEmail", "/admin/retry-email")
      .setHeaders(License.GrantLicenseHeaders)
      .setPayload(License.RetryActivationEmailRequest)
      .addSuccess(License.RetryActivationEmailResponse)
      .addError(BadRequest)
      .addError(Unauthorized)
      .addError(LicenseNotFound)
      .addError(InternalServerError)
      .annotate(OpenApi.Summary, "Retry an activation email for an admin")
  )
  .prefix("/v1")
