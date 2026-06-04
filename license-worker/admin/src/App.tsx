import {
  Activity,
  Ban,
  CircleCheck,
  CircleDashed,
  Copy,
  FlaskConical,
  Gift,
  KeyRound,
  LoaderCircle,
  Mail,
  MessageSquare,
  Monitor,
  Plus,
  RefreshCw,
  Search,
  ShoppingBag,
  Sparkles,
  User,
} from "lucide-react"
import { type FormEvent, useEffect, useMemo, useState } from "react"
import {
  fetchAdminFeedback,
  fetchAdminLicenses,
  grantAdminLicense,
  retryAdminActivationEmail,
} from "./api"
import type {
  AdminFeedbackResponse,
  AdminFeedbackSubmission,
  AdminGrantLicenseResponse,
  AdminLicense,
  AdminLicensesResponse,
  LicenseSource,
  LicenseState,
} from "./types"

type SourceFilter = "all" | LicenseSource
type StatusFilter = "all" | LicenseState | "activated" | "available"
type EmailRetryFeedback = {
  readonly licenseKey: string
  readonly kind: "success" | "error"
  readonly message: string
}

const sourceFilters: readonly SourceFilter[] = ["all", "stripe", "grant"]
const statusFilters: readonly StatusFilter[] = [
  "all",
  "active",
  "activated",
  "available",
  "revoked",
  "refunded",
]

const titleCase = (value: string) => value.charAt(0).toUpperCase() + value.slice(1)

const formatDate = (value: string) =>
  new Intl.DateTimeFormat(undefined, {
    dateStyle: "medium",
    timeStyle: "short",
  }).format(new Date(value))

const matchesSearch = (license: AdminLicense, query: string) => {
  if (!query) return true

  const haystack = [
    license.licenseKey,
    license.email,
    license.source,
    license.stripeMode ?? "",
    license.status,
    license.activationEmailSentAt ?? "",
    license.activationEmailLastError ?? "",
    license.stripeCheckoutSessionId ?? "",
    license.activation?.deviceId ?? "",
    license.activation?.deviceName ?? "",
    license.activation?.deviceModel ?? "",
    license.activation?.osVersion ?? "",
    license.activation?.appVersion ?? "",
  ]
    .join(" ")
    .toLowerCase()

  return haystack.includes(query)
}

const matchesStatus = (license: AdminLicense, status: StatusFilter) => {
  if (status === "all") return true
  if (status === "activated") return license.activation !== null
  if (status === "available") return license.status === "active" && license.activation === null
  return license.status === status
}

const metricItems = (data: AdminLicensesResponse) => [
  { label: "Total", value: data.summary.total, icon: KeyRound },
  { label: "Purchased", value: data.summary.purchased, icon: ShoppingBag },
  { label: "Granted", value: data.summary.granted, icon: Gift },
  { label: "Live", value: data.summary.live, icon: Sparkles },
  { label: "Test", value: data.summary.test, icon: FlaskConical },
  { label: "Active", value: data.summary.active, icon: CircleCheck },
  { label: "Activated", value: data.summary.activated, icon: Activity },
  { label: "Available", value: data.summary.available, icon: CircleDashed },
  { label: "Revoked", value: data.summary.revoked, icon: Ban },
  { label: "Refunded", value: data.summary.refunded, icon: Ban },
]

const copyText = async (value: string) => {
  await navigator.clipboard?.writeText(value)
}

function SourceTabs({
  selected,
  onSelect,
}: {
  readonly selected: SourceFilter
  readonly onSelect: (value: SourceFilter) => void
}) {
  return (
    <div className="segmented" aria-label="Source">
      {sourceFilters.map((source) => (
        <button
          aria-pressed={selected === source}
          className="segment"
          key={source}
          onClick={() => onSelect(source)}
          type="button"
        >
          {source === "all" ? "All" : titleCase(source)}
        </button>
      ))}
    </div>
  )
}

function Metric({ label, value, icon: Icon }: ReturnType<typeof metricItems>[number]) {
  return (
    <div className="metric">
      <span className="metric-icon" aria-hidden="true">
        <Icon size={16} strokeWidth={2.3} />
      </span>
      <span className="metric-label">{label}</span>
      <strong>{value.toLocaleString()}</strong>
    </div>
  )
}

function Badge({ value }: { readonly value: string }) {
  return <span className={`badge badge-${value}`}>{titleCase(value)}</span>
}

function LicenseRow({
  isRetryingEmail,
  license,
  onRetryEmail,
  retryFeedback,
}: {
  readonly isRetryingEmail: boolean
  readonly license: AdminLicense
  readonly onRetryEmail: (license: AdminLicense) => void
  readonly retryFeedback: EmailRetryFeedback | null
}) {
  const retryLabel = license.activationEmailSentAt ? "Resend" : "Retry"

  return (
    <tr>
      <td className="license-cell">
        <code>{license.licenseKey}</code>
        <button
          aria-label={`Copy ${license.licenseKey}`}
          className="icon-button"
          onClick={() => void copyText(license.licenseKey)}
          title="Copy license key"
          type="button"
        >
          <Copy size={15} strokeWidth={2.2} />
        </button>
      </td>
      <td>{license.email}</td>
      <td>
        <Badge value={license.source} />
      </td>
      <td>
        {license.stripeMode ? <Badge value={license.stripeMode} /> : <span className="muted">N/A</span>}
      </td>
      <td>
        <Badge value={license.status} />
      </td>
      <td>
        <span className="stacked email-status-cell">
          {license.activationEmailSentAt ? (
            <>
              <Badge value="sent" />
              <small>{formatDate(license.activationEmailSentAt)}</small>
            </>
          ) : license.activationEmailLastError ? (
            <>
              <Badge value="failed" />
              <small className="email-error">{license.activationEmailLastError}</small>
            </>
          ) : (
            <Badge value="unsent" />
          )}
          <button
            className="mini-button"
            disabled={isRetryingEmail || license.status !== "active"}
            onClick={() => onRetryEmail(license)}
            type="button"
          >
            {isRetryingEmail ? (
              <LoaderCircle className="spin" size={13} strokeWidth={2.2} />
            ) : (
              <RefreshCw size={13} strokeWidth={2.2} />
            )}
            {retryLabel}
          </button>
          {retryFeedback ? (
            <small className={`row-feedback row-feedback-${retryFeedback.kind}`}>
              {retryFeedback.message}
            </small>
          ) : null}
        </span>
      </td>
      <td>
        {license.activation ? (
          <span className="stacked">
            <span>{license.activation.deviceId}</span>
            <small>{formatDate(license.activation.activatedAt)}</small>
          </span>
        ) : (
          <span className="muted">Not activated</span>
        )}
      </td>
      <td>
        {license.stripeCheckoutSessionId ? (
          <button
            aria-label={`Copy checkout session ${license.stripeCheckoutSessionId}`}
            className="session-copy-button"
            onClick={() => void copyText(license.stripeCheckoutSessionId ?? "")}
            title="Copy checkout session id"
            type="button"
          >
            <code className="session-id">{license.stripeCheckoutSessionId}</code>
            <Copy size={14} strokeWidth={2.2} />
          </button>
        ) : (
          <span className="muted">Manual grant</span>
        )}
      </td>
      <td>
        <span className="stacked">
          <span>{formatDate(license.createdAt)}</span>
          <small>Updated {formatDate(license.updatedAt)}</small>
        </span>
      </td>
    </tr>
  )
}

function FeedbackContextItem({
  label,
  value,
}: {
  readonly label: string
  readonly value: string | null | undefined
}) {
  if (!value) return null

  return (
    <span className="feedback-context-item">
      <small>{label}</small>
      <strong>{value}</strong>
    </span>
  )
}

function FeedbackCard({ submission }: { readonly submission: AdminFeedbackSubmission }) {
  return (
    <article className="feedback-card">
      <header className="feedback-card-header">
        <span className="metric-icon" aria-hidden="true">
          <User size={16} strokeWidth={2.3} />
        </span>
        <div>
          <h3>{submission.name}</h3>
          <a href={`mailto:${submission.email}`}>{submission.email}</a>
        </div>
        <span className="feedback-created">{formatDate(submission.createdAt)}</span>
      </header>

      <p className="feedback-message">{submission.message}</p>

      <div className="feedback-context" aria-label="Feedback context">
        <FeedbackContextItem
          label="License"
          value={submission.licenseKey ?? (submission.isDemoMode ? "Demo mode" : null)}
        />
        <FeedbackContextItem label="Device" value={submission.deviceName} />
        <FeedbackContextItem label="Model" value={submission.deviceModel} />
        <FeedbackContextItem label="OS" value={submission.osVersion} />
        <FeedbackContextItem label="App" value={submission.appVersion} />
        <FeedbackContextItem label="Subscription" value={submission.subscription?.status} />
        <FeedbackContextItem label="Plan" value={submission.subscription?.planName} />
        <FeedbackContextItem label="Pricing" value={submission.subscription?.pricing} />
      </div>

      <footer className="feedback-card-footer">
        {submission.licenseKey ? (
          <button
            aria-label={`Copy ${submission.licenseKey}`}
            className="mini-button"
            onClick={() => void copyText(submission.licenseKey ?? "")}
            type="button"
          >
            <Copy size={13} strokeWidth={2.2} />
            Copy license
          </button>
        ) : null}
        <span className="feedback-email-status">
          <Mail size={13} strokeWidth={2.2} />
          {submission.emailedAt
            ? `Emailed ${formatDate(submission.emailedAt)}`
            : submission.emailLastError
              ? `Email failed: ${submission.emailLastError}`
              : "Email pending"}
        </span>
      </footer>
    </article>
  )
}

export function App() {
  const [data, setData] = useState<AdminLicensesResponse | null>(null)
  const [feedbackData, setFeedbackData] = useState<AdminFeedbackResponse | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [isLoading, setIsLoading] = useState(true)
  const [grantEmail, setGrantEmail] = useState("")
  const [grantSendEmail, setGrantSendEmail] = useState(true)
  const [grantError, setGrantError] = useState<string | null>(null)
  const [grantResult, setGrantResult] = useState<AdminGrantLicenseResponse | null>(null)
  const [isGranting, setIsGranting] = useState(false)
  const [retryingEmailKey, setRetryingEmailKey] = useState<string | null>(null)
  const [emailRetryFeedback, setEmailRetryFeedback] = useState<EmailRetryFeedback | null>(null)
  const [query, setQuery] = useState("")
  const [source, setSource] = useState<SourceFilter>("all")
  const [status, setStatus] = useState<StatusFilter>("all")
  const [updatedAt, setUpdatedAt] = useState<Date | null>(null)

  const load = async () => {
    setIsLoading(true)
    setError(null)

    try {
      const [nextData, nextFeedbackData] = await Promise.all([
        fetchAdminLicenses(),
        fetchAdminFeedback(),
      ])
      setData(nextData)
      setFeedbackData(nextFeedbackData)
      setUpdatedAt(new Date())
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Could not load licenses")
    } finally {
      setIsLoading(false)
    }
  }

  const submitGrant = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()

    const email = grantEmail.trim()
    if (!email) {
      setGrantError("Enter an email address.")
      setGrantResult(null)
      return
    }

    setIsGranting(true)
    setGrantError(null)
    setGrantResult(null)

    try {
      const result = await grantAdminLicense({
        email,
        sendEmail: grantSendEmail,
      })
      setGrantResult(result)
      setGrantEmail("")
      setSource("grant")
      setStatus("available")
      await load()
    } catch (cause) {
      setGrantError(cause instanceof Error ? cause.message : "Could not create license grant")
    } finally {
      setIsGranting(false)
    }
  }

  const retryEmail = async (license: AdminLicense) => {
    setRetryingEmailKey(license.licenseKey)
    setEmailRetryFeedback(null)

    try {
      const result = await retryAdminActivationEmail(license.licenseKey)
      setData((current) =>
        current
          ? {
              ...current,
              licenses: current.licenses.map((row) =>
                row.licenseKey === result.licenseKey
                  ? {
                      ...row,
                      activationEmailSentAt: result.activationEmailSentAt,
                      activationEmailLastError: result.activationEmailLastError,
                      updatedAt: new Date().toISOString(),
                    }
                  : row
              ),
            }
          : current
      )
      setEmailRetryFeedback({
        licenseKey: license.licenseKey,
        kind: result.emailSent ? "success" : "error",
        message: result.emailSent
          ? "Email sent"
          : result.activationEmailLastError ?? "Email failed",
      })
      await load()
    } catch (cause) {
      setEmailRetryFeedback({
        licenseKey: license.licenseKey,
        kind: "error",
        message: cause instanceof Error ? cause.message : "Retry failed",
      })
    } finally {
      setRetryingEmailKey(null)
    }
  }

  useEffect(() => {
    void load()
  }, [])

  const normalizedQuery = query.trim().toLowerCase()
  const filteredLicenses = useMemo(
    () =>
      data?.licenses.filter(
        (license) =>
          matchesSearch(license, normalizedQuery) &&
          (source === "all" || license.source === source) &&
          matchesStatus(license, status)
      ) ?? [],
    [data, normalizedQuery, source, status]
  )

  return (
    <main>
      <header className="topbar">
        <div>
          <p className="eyebrow">StarBar</p>
          <h1>License Admin</h1>
        </div>
        <div className="topbar-actions">
          {updatedAt ? <span className="updated">Updated {formatDate(updatedAt.toISOString())}</span> : null}
          <button className="button" disabled={isLoading} onClick={() => void load()} type="button">
            <RefreshCw size={16} strokeWidth={2.2} />
            Refresh
          </button>
        </div>
      </header>

      {error ? <div className="banner">{error}</div> : null}

      {data ? (
        <section className="metrics" aria-label="License summary">
          {metricItems(data).map((item) => (
            <Metric key={item.label} {...item} />
          ))}
        </section>
      ) : null}

      <section className="grant-panel" aria-labelledby="grant-heading">
        <div className="grant-heading">
          <span className="metric-icon" aria-hidden="true">
            <Gift size={16} strokeWidth={2.3} />
          </span>
          <div>
            <h2 id="grant-heading">Grant license</h2>
            <span className="muted">Standalone lifetime license</span>
          </div>
        </div>

        <form className="grant-form" onSubmit={(event) => void submitGrant(event)}>
          <label className="grant-email-field">
            <span>Recipient email</span>
            <span className="grant-input-shell">
              <Mail size={16} strokeWidth={2.2} />
              <input
                autoComplete="email"
                disabled={isGranting}
                inputMode="email"
                onChange={(event) => setGrantEmail(event.target.value)}
                placeholder="person@example.com"
                type="email"
                value={grantEmail}
              />
            </span>
          </label>

          <label className="checkbox-field">
            <input
              checked={grantSendEmail}
              disabled={isGranting}
              onChange={(event) => setGrantSendEmail(event.target.checked)}
              type="checkbox"
            />
            <span>Send activation email</span>
          </label>

          <button className="button button-primary" disabled={isGranting} type="submit">
            {isGranting ? (
              <LoaderCircle className="spin" size={16} strokeWidth={2.2} />
            ) : (
              <Plus size={16} strokeWidth={2.2} />
            )}
            Create grant
          </button>
        </form>

        <div className="grant-feedback" aria-live="polite">
          {grantError ? <div className="banner grant-banner">{grantError}</div> : null}
          {grantResult ? (
            <div className="grant-result">
              <span className="stacked">
                <strong>{grantResult.email}</strong>
                <small>{grantResult.emailSent ? "Activation email sent" : "Email skipped"}</small>
              </span>
              <span className="license-cell">
                <code>{grantResult.licenseKey}</code>
                <button
                  aria-label={`Copy ${grantResult.licenseKey}`}
                  className="icon-button"
                  onClick={() => void copyText(grantResult.licenseKey)}
                  title="Copy license key"
                  type="button"
                >
                  <Copy size={15} strokeWidth={2.2} />
                </button>
              </span>
            </div>
          ) : null}
        </div>
      </section>

      {feedbackData ? (
        <section className="feedback-panel" aria-labelledby="feedback-heading">
          <div className="section-heading">
            <span className="metric-icon" aria-hidden="true">
              <MessageSquare size={16} strokeWidth={2.3} />
            </span>
            <div>
              <h2 id="feedback-heading">Feedback</h2>
              <span className="muted">
                {feedbackData.feedback.length.toLocaleString()} recent submission
                {feedbackData.feedback.length === 1 ? "" : "s"}
              </span>
            </div>
          </div>

          {feedbackData.feedback.length > 0 ? (
            <div className="feedback-grid">
              {feedbackData.feedback.map((submission) => (
                <FeedbackCard key={submission.id} submission={submission} />
              ))}
            </div>
          ) : (
            <div className="feedback-empty">
              <Monitor size={18} strokeWidth={2.2} />
              <span>No feedback yet</span>
            </div>
          )}
        </section>
      ) : null}

      <section className="toolbar" aria-label="License filters">
        <label className="search-field">
          <Search size={16} strokeWidth={2.2} />
          <input
            onChange={(event) => setQuery(event.target.value)}
            placeholder="Search licenses, email, session, device"
            type="search"
            value={query}
          />
        </label>

        <SourceTabs selected={source} onSelect={setSource} />

        <label className="select-field">
          <span>Status</span>
          <select onChange={(event) => setStatus(event.target.value as StatusFilter)} value={status}>
            {statusFilters.map((option) => (
              <option key={option} value={option}>
                {option === "all" ? "All" : titleCase(option)}
              </option>
            ))}
          </select>
        </label>
      </section>

      <section className="table-shell" aria-label="Licenses">
        <div className="table-header">
          <strong>{filteredLicenses.length.toLocaleString()} licenses</strong>
          {isLoading ? <span className="muted">Loading</span> : null}
        </div>
        <div className="table-scroll">
          <table>
            <thead>
              <tr>
                <th>License</th>
                <th>Email</th>
                <th>Source</th>
                <th>Mode</th>
                <th>Status</th>
                <th>Email</th>
                <th>Activation</th>
                <th>Checkout</th>
                <th>Created</th>
              </tr>
            </thead>
            <tbody>
              {filteredLicenses.length > 0 ? (
                filteredLicenses.map((license) => (
                  <LicenseRow
                    isRetryingEmail={retryingEmailKey === license.licenseKey}
                    key={license.licenseKey}
                    license={license}
                    onRetryEmail={(row) => void retryEmail(row)}
                    retryFeedback={
                      emailRetryFeedback?.licenseKey === license.licenseKey
                        ? emailRetryFeedback
                        : null
                    }
                  />
                ))
              ) : (
                <tr>
                  <td className="empty" colSpan={9}>
                    {isLoading ? "Loading licenses" : "No licenses found"}
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </section>
    </main>
  )
}
