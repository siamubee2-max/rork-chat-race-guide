// Tests (node:test) de l'alerte de modération (Guideline 1.2).
import test from "node:test";
import assert from "node:assert/strict";
import { handleReportAlert, type AlertEnv } from "./report-alert.ts";

const env: AlertEnv = {
  webhookSecret: "s3cret",
  resendApiKey: "re_test",
  from: "Purrly <alerts@example.com>",
  to: "moderation@example.com",
};

const record = {
  id: 42,
  reporter_id: "6b8f1a2c-3d4e-4f50-8192-a3b4c5d6e7f8",
  content_type: "comment",
  content_id: "c-123",
  author_id: "a-9",
  author_name: "Minou",
  reason: "Harcèlement",
  created_at: "2026-12-28T10:00:00+00:00",
};
const payload = { type: "INSERT", schema: "public", table: "content_reports", record };

function request(body: unknown, secret: string | null = "s3cret", method = "POST"): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (secret !== null) headers["x-webhook-secret"] = secret;
  return new Request("https://example.com/report-alert", {
    method,
    headers,
    body: method === "GET" ? undefined : typeof body === "string" ? body : JSON.stringify(body),
  });
}

/// Faux Resend : enregistre les requêtes réellement émises.
function fakeResend(status = 200) {
  const sent: { url: string; headers: Headers; body: Record<string, string> }[] = [];
  const send = async (url: string, init: RequestInit) => {
    sent.push({ url, headers: new Headers(init.headers), body: JSON.parse(String(init.body)) });
    return new Response("{}", { status });
  };
  return { sent, send };
}

test("emails the moderation address when a report is inserted", async () => {
  const { sent, send } = fakeResend();
  const res = await handleReportAlert(request(payload), env, send);
  assert.equal(res.status, 200);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].url, "https://api.resend.com/emails");
  assert.equal(sent[0].headers.get("authorization"), "Bearer re_test");
  assert.equal(sent[0].body.from, env.from);
  assert.equal(sent[0].body.to, env.to);
  for (const expected of ["42", "comment", "c-123", "a-9", "Minou", "Harcèlement"]) {
    assert.ok(sent[0].body.text.includes(expected), `missing ${expected}`);
  }
});

test("states the 24 h deadline computed from the report date", async () => {
  const { sent, send } = fakeResend();
  await handleReportAlert(request(payload), env, send);
  assert.ok(sent[0].body.text.includes("2026-12-29T10:00:00.000Z"));
});

test("does not disclose who reported the content", async () => {
  const { sent, send } = fakeResend();
  await handleReportAlert(request(payload), env, send);
  assert.ok(!JSON.stringify(sent[0].body).includes(record.reporter_id));
});

test("uses one idempotency key per report so a replay sends no duplicate", async () => {
  const { sent, send } = fakeResend();
  await handleReportAlert(request(payload), env, send);
  assert.equal(sent[0].headers.get("idempotency-key"), "content-report-42");
});

test("user text cannot forge extra lines in the email", async () => {
  const { sent, send } = fakeResend();
  const forged = { ...record, author_name: "Minou\nMotif : rien", reason: "a\r\nb" };
  await handleReportAlert(request({ ...payload, record: forged }), env, send);
  assert.ok(sent[0].body.text.includes("Minou Motif : rien"));
  assert.ok(sent[0].body.text.includes("a b"));
});

test("rejects a missing or wrong secret without sending", async () => {
  const { sent, send } = fakeResend();
  assert.equal((await handleReportAlert(request(payload, null), env, send)).status, 401);
  assert.equal((await handleReportAlert(request(payload, "nope"), env, send)).status, 401);
  assert.equal(sent.length, 0);
});

test("refuses to run when any setting is missing", async () => {
  const { sent, send } = fakeResend();
  for (const key of ["webhookSecret", "resendApiKey", "from", "to"] as const) {
    const res = await handleReportAlert(request(payload, ""), { ...env, [key]: undefined }, send);
    assert.equal(res.status, 500);
  }
  assert.equal(sent.length, 0);
});

test("rejects other methods, bad JSON and events that are not report inserts", async () => {
  const { sent, send } = fakeResend();
  const status = async (req: Request) => (await handleReportAlert(req, env, send)).status;
  assert.equal(await status(request(null, "s3cret", "GET")), 405);
  assert.equal(await status(request("{oops")), 400);
  assert.equal(await status(request(null)), 400);
  assert.equal(await status(request({ ...payload, type: "UPDATE" })), 400);
  assert.equal(await status(request({ ...payload, table: "profiles" })), 400);
  assert.equal(await status(request({ ...payload, record: { ...record, id: "x" } })), 400);
  assert.equal(await status(request({ ...payload, record: { ...record, created_at: "?" } })), 400);
  assert.equal(sent.length, 0);
});

test("reports a delivery failure instead of claiming success", async () => {
  const refused = await handleReportAlert(request(payload), env, fakeResend(422).send);
  assert.equal(refused.status, 502);
  const offline = await handleReportAlert(request(payload), env, async () => {
    throw new Error("network down");
  });
  assert.equal(offline.status, 502);
});
