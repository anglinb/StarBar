export type LicenseSource = "stripe" | "grant"
export type LicenseState = "active" | "revoked" | "refunded"
export type StripeMode = "test" | "live"

export interface AdminLicenseActivation {
  readonly deviceId: string
  readonly activatedAt: string
  readonly lastCheckedAt: string
}

export interface AdminLicense {
  readonly licenseKey: string
  readonly email: string
  readonly source: LicenseSource
  readonly stripeMode: StripeMode | null
  readonly status: LicenseState
  readonly stripeCheckoutSessionId: string | null
  readonly activationEmailSentAt: string | null
  readonly activationEmailLastError: string | null
  readonly createdAt: string
  readonly updatedAt: string
  readonly activation: AdminLicenseActivation | null
}

export interface AdminLicenseSummary {
  readonly total: number
  readonly purchased: number
  readonly granted: number
  readonly test: number
  readonly live: number
  readonly active: number
  readonly revoked: number
  readonly refunded: number
  readonly activated: number
  readonly available: number
}

export interface AdminLicensesResponse {
  readonly object: "adminLicenses"
  readonly summary: AdminLicenseSummary
  readonly licenses: readonly AdminLicense[]
}

export interface AdminGrantLicenseRequest {
  readonly email: string
  readonly sendEmail: boolean
}

export interface AdminGrantLicenseResponse {
  readonly object: "licenseGrant"
  readonly licenseKey: string
  readonly email: string
  readonly status: "active"
  readonly emailSent: boolean
}

export interface AdminRetryActivationEmailResponse {
  readonly object: "activationEmailRetry"
  readonly licenseKey: string
  readonly email: string
  readonly emailSent: boolean
  readonly activationEmailSentAt: string | null
  readonly activationEmailLastError: string | null
}
