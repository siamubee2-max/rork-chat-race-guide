-- Alerte de modération (Guideline 1.2) — NOT APPLIED. Review, then apply on the Purrly project.
--
-- Avant : un signalement arrivait dans public.content_reports sans prévenir personne,
-- alors que l'app promet un traitement sous 24 h.
-- Maintenant : chaque INSERT appelle l'Edge Function `report-alert`, qui envoie un e-mail.
--
-- Prérequis (sinon le trigger ne fait qu'émettre un WARNING) : la fonction est déployée
-- et deux secrets existent dans le Vault :
--   select vault.create_secret('https://<REF>.supabase.co/functions/v1/report-alert', 'report_alert_url');
--   select vault.create_secret('<même valeur que REPORT_ALERT_SECRET>', 'report_alert_secret');
--
-- Un échec de l'alerte n'annule JAMAIS le signalement. pg_net ne réessaie pas : garder un
-- contrôle quotidien des lignes `status = 'open'`.
-- Diagnostic : select * from net._http_response order by created desc limit 20;

create extension if not exists pg_net;

create or replace function public.notify_content_report()
returns trigger
language plpgsql
security definer            -- lit le Vault, inaccessible aux clients
set search_path = ''
as $$
declare
  v_url    text;
  v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'report_alert_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'report_alert_secret';
  if v_url is null or v_secret is null then
    raise warning 'content_reports: alert not configured (report %)', new.id;
    return null;
  end if;

  perform net.http_post(
    url     := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-secret', v_secret),
    body    := jsonb_build_object(
      'type', tg_op, 'schema', tg_table_schema, 'table', tg_table_name,
      'record', to_jsonb(new) - 'reporter_id'   -- l'identité du signalant reste en base
    ),
    timeout_milliseconds := 15000
  );
  return null;
exception when others then
  raise warning 'content_reports: alert failed (report %): %', new.id, sqlerrm;
  return null;
end $$;

revoke all on function public.notify_content_report() from public, anon, authenticated;

drop trigger if exists content_reports_alert on public.content_reports;
create trigger content_reports_alert
  after insert on public.content_reports
  for each row execute function public.notify_content_report();
