import { Schema } from "effect"

export const DeviceId = Schema.String.pipe(
  Schema.minLength(1),
  Schema.maxLength(256),
  Schema.brand("DeviceId")
)
export type DeviceId = typeof DeviceId.Type

export const LicenseKey = Schema.String.pipe(
  Schema.minLength(8),
  Schema.maxLength(64),
  Schema.pattern(/^[A-Z0-9-]+$/),
  Schema.brand("LicenseKey")
)
export type LicenseKey = typeof LicenseKey.Type

export const EmailAddress = Schema.String.pipe(
  Schema.minLength(3),
  Schema.maxLength(254),
  Schema.pattern(/^[^\s@]+@[^\s@]+\.[^\s@]+$/),
  Schema.brand("EmailAddress")
)
export type EmailAddress = typeof EmailAddress.Type

export const LicenseState = Schema.Literal("active", "revoked", "refunded")
export type LicenseState = typeof LicenseState.Type

export const LicenseSource = Schema.Literal("stripe", "grant")
export type LicenseSource = typeof LicenseSource.Type

export const StripeMode = Schema.Literal("test", "live")
export type StripeMode = typeof StripeMode.Type

const DeviceMetadataField = Schema.String.pipe(Schema.minLength(1), Schema.maxLength(256))
const FeedbackName = Schema.String.pipe(Schema.minLength(1), Schema.maxLength(160))
const FeedbackMessage = Schema.String.pipe(Schema.minLength(1), Schema.maxLength(5000))

export const LicenseStatus = Schema.Literal(
  "available",
  "active",
  "activatedOnAnotherDevice",
  "revoked",
  "refunded",
  "expired"
)
export type LicenseStatus = typeof LicenseStatus.Type

export const SubscriptionStatus = Schema.Literal(
  "active",
  "available",
  "lifetime",
  "scheduledCancellation",
  "expired",
  "revoked",
  "refunded",
  "unknown"
)
export type SubscriptionStatus = typeof SubscriptionStatus.Type

export const LicenseStatusSignatureAlgorithm = Schema.Literal("ECDSA_P256_SHA256")
export type LicenseStatusSignatureAlgorithm = typeof LicenseStatusSignatureAlgorithm.Type

export class LicenseDeviceRequest extends Schema.Class<LicenseDeviceRequest>(
  "LicenseDeviceRequest"
)({
  DeviceID: DeviceId,
  LicenseKey: LicenseKey,
  DeviceName: Schema.optional(DeviceMetadataField),
  DeviceModel: Schema.optional(DeviceMetadataField),
  OSVersion: Schema.optional(DeviceMetadataField),
  AppVersion: Schema.optional(DeviceMetadataField),
}) {}

export class LicenseSubscriptionInfo extends Schema.Class<LicenseSubscriptionInfo>(
  "LicenseSubscriptionInfo"
)({
  status: SubscriptionStatus,
  planName: Schema.String,
  pricing: Schema.String,
  nextRenewalAt: Schema.NullOr(Schema.String),
  isLifetime: Schema.Boolean,
  manageAvailable: Schema.Boolean,
}) {}

const LicenseStatusResponseFields = {
  object: Schema.Literal("licenseStatus"),
  status: LicenseStatus,
  licenseKey: LicenseKey,
  deviceId: DeviceId,
  message: Schema.String,
  activatedAt: Schema.NullOr(Schema.String),
  lastCheckedAt: Schema.NullOr(Schema.String),
  subscription: LicenseSubscriptionInfo,
}

export class UnsignedLicenseStatusResponse extends Schema.Class<UnsignedLicenseStatusResponse>(
  "UnsignedLicenseStatusResponse"
)({
  ...LicenseStatusResponseFields,
}) {}

export class LicenseStatusSignature extends Schema.Class<LicenseStatusSignature>(
  "LicenseStatusSignature"
)({
  algorithm: LicenseStatusSignatureAlgorithm,
  keyId: Schema.String.pipe(Schema.minLength(1), Schema.maxLength(128)),
  signedAt: Schema.String.pipe(Schema.minLength(1), Schema.maxLength(64)),
  value: Schema.String.pipe(Schema.minLength(1)),
}) {}

export class LicenseStatusResponse extends Schema.Class<LicenseStatusResponse>(
  "LicenseStatusResponse"
)({
  ...LicenseStatusResponseFields,
  signature: LicenseStatusSignature,
}) {}

export class LicenseActivationResponse extends Schema.Class<LicenseActivationResponse>(
  "LicenseActivationResponse"
)({
  object: Schema.Literal("licenseActivation"),
  status: Schema.Literal("active"),
  licenseKey: LicenseKey,
  deviceId: DeviceId,
  message: Schema.String,
  activatedAt: Schema.String,
  alreadyActivated: Schema.Boolean,
}) {}

export class PostPurchaseRequest extends Schema.Class<PostPurchaseRequest>(
  "PostPurchaseRequest"
)({
  stripeCheckoutSessionId: Schema.String.pipe(Schema.minLength(1), Schema.maxLength(256)),
  stripeMode: Schema.optional(StripeMode),
}) {}

export class ForgotLicenseRequest extends Schema.Class<ForgotLicenseRequest>(
  "ForgotLicenseRequest"
)({
  email: EmailAddress,
}) {}

export const CheckoutPlan = Schema.Literal("annual", "founders")
export type CheckoutPlan = typeof CheckoutPlan.Type

export class CreateCheckoutSessionRequest extends Schema.Class<CreateCheckoutSessionRequest>(
  "CreateCheckoutSessionRequest"
)({
  plan: Schema.optionalWith(CheckoutPlan, { default: () => "founders" as const }),
  email: Schema.optional(EmailAddress),
  stripeMode: Schema.optionalWith(StripeMode, { default: () => "live" as const }),
}) {}

export class CreateCheckoutSessionResponse extends Schema.Class<CreateCheckoutSessionResponse>(
  "CreateCheckoutSessionResponse"
)({
  object: Schema.Literal("checkoutSession"),
  plan: CheckoutPlan,
  stripeMode: StripeMode,
  stripeCheckoutSessionId: Schema.String,
  url: Schema.String.pipe(Schema.minLength(1)),
}) {}

export class CreateManageSessionResponse extends Schema.Class<CreateManageSessionResponse>(
  "CreateManageSessionResponse"
)({
  object: Schema.Literal("subscriptionManageSession"),
  url: Schema.String.pipe(Schema.minLength(1)),
}) {}

export class PostPurchaseResponse extends Schema.Class<PostPurchaseResponse>(
  "PostPurchaseResponse"
)({
  object: Schema.Literal("license"),
  licenseKey: LicenseKey,
  email: EmailAddress,
  stripeMode: StripeMode,
  stripeCheckoutSessionId: Schema.String,
  status: Schema.Literal("active"),
  emailSent: Schema.Boolean,
  alreadyProcessed: Schema.Boolean,
}) {}

export class ForgotLicenseResponse extends Schema.Class<ForgotLicenseResponse>(
  "ForgotLicenseResponse"
)({
  object: Schema.Literal("forgotLicense"),
  email: EmailAddress,
  message: Schema.String,
}) {}

export class GrantLicenseHeaders extends Schema.Class<GrantLicenseHeaders>(
  "GrantLicenseHeaders"
)({
  authorization: Schema.optionalWith(Schema.String, { default: () => "" }),
}) {}

export class GrantLicenseRequest extends Schema.Class<GrantLicenseRequest>(
  "GrantLicenseRequest"
)({
  email: EmailAddress,
  sendEmail: Schema.optionalWith(Schema.Boolean, { default: () => true }),
}) {}

export class GrantLicenseResponse extends Schema.Class<GrantLicenseResponse>(
  "GrantLicenseResponse"
)({
  object: Schema.Literal("licenseGrant"),
  licenseKey: LicenseKey,
  email: EmailAddress,
  status: Schema.Literal("active"),
  emailSent: Schema.Boolean,
}) {}

export class RetryActivationEmailRequest extends Schema.Class<RetryActivationEmailRequest>(
  "RetryActivationEmailRequest"
)({
  licenseKey: LicenseKey,
}) {}

export class RetryActivationEmailResponse extends Schema.Class<RetryActivationEmailResponse>(
  "RetryActivationEmailResponse"
)({
  object: Schema.Literal("activationEmailRetry"),
  licenseKey: LicenseKey,
  email: EmailAddress,
  emailSent: Schema.Boolean,
  activationEmailSentAt: Schema.NullOr(Schema.String),
  activationEmailLastError: Schema.NullOr(Schema.String),
}) {}

export class FeedbackRequest extends Schema.Class<FeedbackRequest>("FeedbackRequest")({
  Name: FeedbackName,
  Email: EmailAddress,
  Message: FeedbackMessage,
  LicenseKey: Schema.optional(LicenseKey),
  DeviceID: Schema.optional(DeviceId),
  DeviceName: Schema.optional(DeviceMetadataField),
  DeviceModel: Schema.optional(DeviceMetadataField),
  OSVersion: Schema.optional(DeviceMetadataField),
  AppVersion: Schema.optional(DeviceMetadataField),
  IsDemoMode: Schema.optionalWith(Schema.Boolean, { default: () => false }),
  Subscription: Schema.optional(LicenseSubscriptionInfo),
}) {}

export class FeedbackResponse extends Schema.Class<FeedbackResponse>("FeedbackResponse")({
  object: Schema.Literal("feedbackSubmission"),
  id: Schema.String.pipe(Schema.minLength(1), Schema.maxLength(128)),
  emailSent: Schema.Boolean,
  createdAt: Schema.String,
  message: Schema.String,
}) {}

export class AdminLicenseActivation extends Schema.Class<AdminLicenseActivation>(
  "AdminLicenseActivation"
)({
  deviceId: DeviceId,
  deviceName: Schema.NullOr(Schema.String),
  deviceModel: Schema.NullOr(Schema.String),
  osVersion: Schema.NullOr(Schema.String),
  appVersion: Schema.NullOr(Schema.String),
  activatedAt: Schema.String,
  lastCheckedAt: Schema.String,
}) {}

export class AdminLicense extends Schema.Class<AdminLicense>("AdminLicense")({
  licenseKey: LicenseKey,
  email: EmailAddress,
  source: LicenseSource,
  stripeMode: Schema.NullOr(StripeMode),
  status: LicenseState,
  stripeCheckoutSessionId: Schema.NullOr(Schema.String),
  activationEmailSentAt: Schema.NullOr(Schema.String),
  activationEmailLastError: Schema.NullOr(Schema.String),
  createdAt: Schema.String,
  updatedAt: Schema.String,
  activation: Schema.NullOr(AdminLicenseActivation),
}) {}

export class AdminFeedbackSubmission extends Schema.Class<AdminFeedbackSubmission>(
  "AdminFeedbackSubmission"
)({
  id: Schema.String,
  name: Schema.String,
  email: EmailAddress,
  message: Schema.String,
  licenseKey: Schema.NullOr(LicenseKey),
  deviceId: Schema.NullOr(DeviceId),
  deviceName: Schema.NullOr(Schema.String),
  deviceModel: Schema.NullOr(Schema.String),
  osVersion: Schema.NullOr(Schema.String),
  appVersion: Schema.NullOr(Schema.String),
  isDemoMode: Schema.Boolean,
  subscription: Schema.NullOr(LicenseSubscriptionInfo),
  createdAt: Schema.String,
  emailedAt: Schema.NullOr(Schema.String),
  emailLastError: Schema.NullOr(Schema.String),
}) {}

export class AdminLicenseSummary extends Schema.Class<AdminLicenseSummary>(
  "AdminLicenseSummary"
)({
  total: Schema.Number,
  purchased: Schema.Number,
  granted: Schema.Number,
  test: Schema.Number,
  live: Schema.Number,
  active: Schema.Number,
  revoked: Schema.Number,
  refunded: Schema.Number,
  activated: Schema.Number,
  available: Schema.Number,
}) {}

export class AdminLicensesResponse extends Schema.Class<AdminLicensesResponse>(
  "AdminLicensesResponse"
)({
  object: Schema.Literal("adminLicenses"),
  summary: AdminLicenseSummary,
  licenses: Schema.Array(AdminLicense),
}) {}

export class AdminFeedbackResponse extends Schema.Class<AdminFeedbackResponse>(
  "AdminFeedbackResponse"
)({
  object: Schema.Literal("adminFeedback"),
  feedback: Schema.Array(AdminFeedbackSubmission),
}) {}
