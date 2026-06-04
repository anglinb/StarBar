import type {
  AdminFeedbackResponse,
  AdminGrantLicenseRequest,
  AdminGrantLicenseResponse,
  AdminLicensesResponse,
  AdminRetryActivationEmailResponse,
} from "./types"

const errorMessageFromResponse = async (response: Response, fallback: string) => {
  try {
    const body = (await response.json()) as unknown
    if (typeof body === "object" && body !== null) {
      const maybeDetail = "detail" in body ? body.detail : undefined
      const maybeError = "error" in body ? body.error : undefined
      if (typeof maybeDetail === "string") return maybeDetail
      if (typeof maybeError === "string") return maybeError
    }
  } catch {
    // The caller already has a contextual fallback.
  }

  return fallback
}

export const fetchAdminLicenses = async () => {
  const response = await fetch("/admin/data", {
    credentials: "same-origin",
    headers: {
      accept: "application/json",
    },
  })

  if (!response.ok) {
    throw new Error(
      response.status === 401
        ? "Authentication required"
        : `Could not load licenses (${response.status})`
    )
  }

  const data = (await response.json()) as AdminLicensesResponse
  if (data.object !== "adminLicenses" || !Array.isArray(data.licenses)) {
    throw new Error("Admin response was not recognized")
  }

  return data
}

export const fetchAdminFeedback = async () => {
  const response = await fetch("/admin/feedback", {
    credentials: "same-origin",
    headers: {
      accept: "application/json",
    },
  })

  if (!response.ok) {
    throw new Error(
      response.status === 401
        ? "Authentication required"
        : `Could not load feedback (${response.status})`
    )
  }

  const data = (await response.json()) as AdminFeedbackResponse
  if (data.object !== "adminFeedback" || !Array.isArray(data.feedback)) {
    throw new Error("Admin feedback response was not recognized")
  }

  return data
}

export const grantAdminLicense = async (payload: AdminGrantLicenseRequest) => {
  const response = await fetch("/admin/grant", {
    method: "POST",
    credentials: "same-origin",
    headers: {
      accept: "application/json",
      "content-type": "application/json",
    },
    body: JSON.stringify(payload),
  })

  if (!response.ok) {
    throw new Error(
      await errorMessageFromResponse(
        response,
        response.status === 401
          ? "Authentication required"
          : `Could not create license grant (${response.status})`
      )
    )
  }

  const data = (await response.json()) as AdminGrantLicenseResponse
  if (data.object !== "licenseGrant" || typeof data.licenseKey !== "string") {
    throw new Error("License grant response was not recognized")
  }

  return data
}

export const retryAdminActivationEmail = async (licenseKey: string) => {
  const response = await fetch("/admin/retry-email", {
    method: "POST",
    credentials: "same-origin",
    headers: {
      accept: "application/json",
      "content-type": "application/json",
    },
    body: JSON.stringify({ licenseKey }),
  })

  if (!response.ok) {
    throw new Error(
      await errorMessageFromResponse(
        response,
        response.status === 401
          ? "Authentication required"
          : `Could not retry activation email (${response.status})`
      )
    )
  }

  const data = (await response.json()) as AdminRetryActivationEmailResponse
  if (data.object !== "activationEmailRetry" || typeof data.licenseKey !== "string") {
    throw new Error("Activation email retry response was not recognized")
  }

  return data
}
