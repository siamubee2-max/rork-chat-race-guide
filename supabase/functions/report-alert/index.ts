// Supabase Edge Function: report-alert
// Envoie un e-mail à la modération pour chaque ligne insérée dans
// public.content_reports (trigger : migrations/20261228_content_report_alert.sql).
//
// Auth : en-tête x-webhook-secret comparé à REPORT_ALERT_SECRET.
// À déployer avec --no-verify-jwt (l'appel vient de la base, sans JWT utilisateur).

import { handleReportAlert } from "../_shared/report-alert.ts";

Deno.serve((req: Request) =>
  handleReportAlert(req, {
    webhookSecret: Deno.env.get("REPORT_ALERT_SECRET"),
    resendApiKey: Deno.env.get("RESEND_API_KEY"),
    from: Deno.env.get("REPORT_ALERT_FROM"),
    to: Deno.env.get("REPORT_ALERT_TO"),
  }, fetch)
);
