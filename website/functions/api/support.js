const DEFAULT_INBOX_FORM_ENDPOINT =
  "https://megabox-headless-inbox.banglin.workers.dev/v1/mailboxes/support%40starbar.app/forms/support/submissions";
const TURNSTILE_SITEVERIFY_URL = "https://challenges.cloudflare.com/turnstile/v0/siteverify";

const json = (body, init = {}) =>
  new Response(JSON.stringify(body), {
    ...init,
    headers: {
      "content-type": "application/json; charset=utf-8",
      ...init.headers,
    },
  });

const corsHeaders = {
  "access-control-allow-headers": "content-type",
  "access-control-allow-methods": "POST, OPTIONS",
  "access-control-allow-origin": "*",
};

const appendField = (fields, key, value) => {
  const existing = fields[key];
  if (existing === undefined) {
    fields[key] = value;
  } else if (Array.isArray(existing)) {
    existing.push(value);
  } else {
    fields[key] = [existing, value];
  }
};

const verifyTurnstile = async ({ env, request, token }) => {
  const secret = env.TURNSTILE_SECRET_KEY?.trim();
  if (!secret) return;

  if (!token) {
    return json({ error: "missing_turnstile_token" }, { headers: corsHeaders, status: 400 });
  }

  const body = new FormData();
  body.set("secret", secret);
  body.set("response", token);
  body.set("idempotency_key", crypto.randomUUID());

  const remoteIp = request.headers.get("cf-connecting-ip");
  if (remoteIp) body.set("remoteip", remoteIp);

  const response = await fetch(TURNSTILE_SITEVERIFY_URL, { body, method: "POST" });
  const result = await response.json();

  if (!result.success) {
    return json(
      { error: "invalid_turnstile_token", codes: result["error-codes"] ?? [] },
      { headers: corsHeaders, status: 400 },
    );
  }
};

export const onRequestOptions = () => new Response(null, { headers: corsHeaders, status: 204 });

export const onRequestPost = async ({ request, env }) => {
  const inboxFormToken = env.INBOX_FORM_TOKEN?.trim();
  if (!inboxFormToken) {
    return json({ error: "support_form_not_configured" }, { headers: corsHeaders, status: 500 });
  }

  const formData = await request.formData();
  if (formData.get("_honey")) {
    return json({ ok: true }, { headers: corsHeaders, status: 202 });
  }

  const fields = {};
  let turnstileToken;

  for (const [key, value] of formData.entries()) {
    if (key === "_honey") continue;
    if (key === "cf-turnstile-response" || key === "turnstileToken") {
      turnstileToken = String(value);
      continue;
    }
    if (typeof value === "string") {
      appendField(fields, key, value);
    }
  }

  const turnstileError = await verifyTurnstile({ env, request, token: turnstileToken });
  if (turnstileError) return turnstileError;

  const endpoint = env.INBOX_FORM_ENDPOINT?.trim() || DEFAULT_INBOX_FORM_ENDPOINT;
  const response = await fetch(endpoint, {
    body: JSON.stringify({
      ...(turnstileToken ? { turnstileToken } : {}),
      fields,
      metadata: {
        origin: request.headers.get("origin") ?? "unknown",
        source: "starbar.app/support",
        userAgent: request.headers.get("user-agent") ?? "unknown",
      },
    }),
    headers: {
      "content-type": "application/json",
      "x-form-token": inboxFormToken,
    },
    method: "POST",
  });

  if (!response.ok) {
    return json({ error: "support_form_delivery_failed" }, { headers: corsHeaders, status: 502 });
  }

  const message = await response.json();
  return json({ id: message.id, ok: true }, { headers: corsHeaders, status: 202 });
};
