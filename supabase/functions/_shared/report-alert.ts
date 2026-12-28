// Alerte de modération : un e-mail par nouveau signalement (Guideline 1.2,
// « traitement sous 24 h »). Appelée par le trigger de `content_reports`.
import { constantTimeEqual } from "./validation.ts";

const RESEND_URL = "https://api.resend.com/emails";
const DEADLINE_MS = 24 * 60 * 60 * 1000;
const SEND_TIMEOUT_MS = 10_000;

export interface AlertEnv {
  webhookSecret?: string;
  resendApiKey?: string;
  from?: string;
  to?: string;
}
export type Send = (url: string, init: RequestInit) => Promise<Response>;

interface Report {
  id: number;
  createdAt: Date;
  lines: string[];
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/// Texte saisi par un utilisateur : ramené sur une ligne, pour qu'il ne puisse
/// pas imiter une autre rubrique de l'e-mail.
function oneLine(value: unknown): string {
  return typeof value === "string" ? value.replace(/\s+/g, " ").trim() : "";
}

function parseReport(payload: unknown): Report | null {
  const p = payload as { type?: unknown; table?: unknown; record?: Record<string, unknown> } | null;
  if (p?.type !== "INSERT" || p.table !== "content_reports" || !p.record) return null;
  const r = p.record;
  const createdAt = new Date(String(r.created_at));
  if (!Number.isSafeInteger(r.id) || Number.isNaN(createdAt.getTime())) return null;
  return {
    id: r.id as number,
    createdAt,
    lines: [
      `Type : ${oneLine(r.content_type)}`,
      `Contenu : ${oneLine(r.content_id)}`,
      `Auteur : ${oneLine(r.author_name) || "inconnu"} (${oneLine(r.author_id) || "sans identifiant"})`,
      `Motif : ${oneLine(r.reason)}`,
    ],
  };
}

export async function handleReportAlert(req: Request, env: AlertEnv, send: Send): Promise<Response> {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const { webhookSecret, resendApiKey, from, to } = env;
  if (!webhookSecret || !resendApiKey || !from || !to) {
    console.error("report-alert: missing configuration");
    return json({ error: "Server not configured." }, 500);
  }
  if (!(await constantTimeEqual(req.headers.get("x-webhook-secret") ?? "", webhookSecret))) {
    return json({ error: "Unauthorized" }, 401);
  }

  const report = parseReport(await req.json().catch(() => null));
  if (!report) return json({ error: "Invalid payload" }, 400);

  const deadline = new Date(report.createdAt.getTime() + DEADLINE_MS);
  const text = [
    `Nouveau signalement n° ${report.id}`,
    "",
    ...report.lines,
    "",
    `Reçu le : ${report.createdAt.toISOString()}`,
    `À traiter avant le : ${deadline.toISOString()}`,
    "",
    "Après traitement, mettre à jour `status` dans la table content_reports.",
  ].join("\n");

  try {
    const res = await send(RESEND_URL, {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${resendApiKey}`,
        "Content-Type": "application/json",
        "Idempotency-Key": `content-report-${report.id}`,
      },
      body: JSON.stringify({
        from,
        to,
        subject: `[Purrly] Signalement n° ${report.id} à traiter sous 24 h`,
        text,
      }),
      signal: AbortSignal.timeout(SEND_TIMEOUT_MS),
    });
    if (!res.ok) throw new Error(`Resend HTTP ${res.status}`);
  } catch (e) {
    console.error(`report-alert: report ${report.id} not sent:`, e instanceof Error ? e.message : e);
    return json({ error: "Alert not sent" }, 502);
  }
  return json({ sent: true }, 200);
}
