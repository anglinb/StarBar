import { HttpApiSchema } from "@effect/platform"
import { Predicate, Schema } from "effect"

const baseFields = {
  type: Schema.String,
  title: Schema.String,
  detail: Schema.String,
}

const ActivatedDeviceInfo = Schema.Struct({
  deviceId: Schema.String,
  deviceName: Schema.NullOr(Schema.String),
  deviceModel: Schema.NullOr(Schema.String),
  osVersion: Schema.NullOr(Schema.String),
  appVersion: Schema.NullOr(Schema.String),
  activatedAt: Schema.String,
  lastCheckedAt: Schema.String,
})

type ActivatedDeviceInfo = typeof ActivatedDeviceInfo.Type

export class BadRequest extends Schema.TaggedError<BadRequest>()(
  "errors/BadRequest",
  {
    ...baseFields,
    type: Schema.optionalWith(baseFields.type, {
      default: () => "https://license.starbar.app/errors/bad-request",
    }),
  },
  HttpApiSchema.annotations({ status: 400, title: "BadRequest" })
) {
  static invalidPayload(detail: string) {
    return new BadRequest({
      title: "Invalid request payload",
      detail,
    })
  }

  static is(u: unknown): u is BadRequest {
    return Predicate.isTagged(u, "errors/BadRequest")
  }
}

export class LicenseNotFound extends Schema.TaggedError<LicenseNotFound>()(
  "errors/LicenseNotFound",
  {
    ...baseFields,
    type: Schema.optionalWith(baseFields.type, {
      default: () => "https://license.starbar.app/errors/license-not-found",
    }),
  },
  HttpApiSchema.annotations({ status: 404, title: "LicenseNotFound" })
) {
  static forKey() {
    return new LicenseNotFound({
      title: "License key not found",
      detail: "No StarBar license exists for the provided license key.",
    })
  }

  static is(u: unknown): u is LicenseNotFound {
    return Predicate.isTagged(u, "errors/LicenseNotFound")
  }
}

export class LicenseUnavailable extends Schema.TaggedError<LicenseUnavailable>()(
  "errors/LicenseUnavailable",
  {
    ...baseFields,
    type: Schema.optionalWith(baseFields.type, {
      default: () => "https://license.starbar.app/errors/license-unavailable",
    }),
  },
  HttpApiSchema.annotations({ status: 403, title: "LicenseUnavailable" })
) {
  static forStatus(status: string) {
    return new LicenseUnavailable({
      title: "License is not active",
      detail: `This license is ${status} and cannot be activated.`,
    })
  }

  static is(u: unknown): u is LicenseUnavailable {
    return Predicate.isTagged(u, "errors/LicenseUnavailable")
  }
}

export class ActivationLimitExceeded extends Schema.TaggedError<ActivationLimitExceeded>()(
  "errors/ActivationLimitExceeded",
  {
    ...baseFields,
    otherDevice: Schema.NullOr(ActivatedDeviceInfo),
    type: Schema.optionalWith(baseFields.type, {
      default: () => "https://license.starbar.app/errors/activation-limit-exceeded",
    }),
  },
  HttpApiSchema.annotations({ status: 409, title: "ActivationLimitExceeded" })
) {
  static forDevice(otherDevice: ActivatedDeviceInfo | null = null) {
    const deviceName = otherDevice?.deviceName?.trim()
    return new ActivationLimitExceeded({
      title: "License already activated",
      detail: deviceName
        ? `This license is already being used on ${deviceName}.`
        : "This license is already being used on another Mac.",
      otherDevice,
    })
  }

  static is(u: unknown): u is ActivationLimitExceeded {
    return Predicate.isTagged(u, "errors/ActivationLimitExceeded")
  }
}

export class Unauthorized extends Schema.TaggedError<Unauthorized>()(
  "errors/Unauthorized",
  {
    ...baseFields,
    type: Schema.optionalWith(baseFields.type, {
      default: () => "https://license.starbar.app/errors/unauthorized",
    }),
  },
  HttpApiSchema.annotations({ status: 401, title: "Unauthorized" })
) {
  static invalidAdminToken() {
    return new Unauthorized({
      title: "Unauthorized",
      detail: "A valid admin bearer token is required to grant standalone licenses.",
    })
  }

  static is(u: unknown): u is Unauthorized {
    return Predicate.isTagged(u, "errors/Unauthorized")
  }
}

export class InternalServerError extends Schema.TaggedError<InternalServerError>()(
  "errors/InternalServerError",
  {
    ...baseFields,
    cause: Schema.Defect,
    type: Schema.optionalWith(baseFields.type, {
      default: () => "https://license.starbar.app/errors/internal",
    }),
  },
  HttpApiSchema.annotations({ status: 500, title: "InternalServerError" })
) {
  static is(u: unknown): u is InternalServerError {
    return Predicate.isTagged(u, "errors/InternalServerError")
  }
}
