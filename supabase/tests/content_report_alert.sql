-- Test du trigger d'alerte (lancé par run.sh sur une base jetable, JAMAIS en production).
-- `net` et `vault` sont remplacés par des doublures : aucune requête n'est émise.
\set ON_ERROR_STOP on

insert into auth.users (id) values ('6b8f1a2c-3d4e-4f50-8192-a3b4c5d6e7f8');
grant usage on schema public to authenticated;
select set_config('test.uid', '6b8f1a2c-3d4e-4f50-8192-a3b4c5d6e7f8', false);

-- 1. Sans secrets Vault : le signalement est enregistré, rien n'est envoyé.
set role authenticated;
insert into public.content_reports (content_type, content_id, reason) values ('post', 'p1', 'spam');
reset role;
do $$ begin
  assert (select count(*) from public.content_reports) = 1, 'report lost when secrets are missing';
  assert (select count(*) from net.calls) = 0, 'request sent without configuration';
end $$;

-- 2. Configuré : une requête par signalement, avec le secret et la ligne insérée.
insert into vault.decrypted_secrets values
  ('report_alert_url', 'https://example.com/functions/v1/report-alert'),
  ('report_alert_secret', 's3cret');
set role authenticated;
insert into public.content_reports (content_type, content_id, author_name, reason)
  values ('comment', 'c1', 'Minou', 'insulte');
reset role;
do $$ declare c net.calls; begin
  assert (select count(*) from net.calls) = 1, 'expected exactly one request';
  select * into c from net.calls;
  assert c.url = 'https://example.com/functions/v1/report-alert', 'wrong url';
  assert c.headers->>'x-webhook-secret' = 's3cret', 'missing secret header';
  assert c.body->>'type' = 'INSERT' and c.body->>'table' = 'content_reports', 'wrong event';
  assert c.body->'record'->>'content_id' = 'c1', 'wrong record';
  assert c.body->'record'->>'reason' = 'insulte', 'wrong reason';
  assert not (c.body->'record' ? 'reporter_id'), 'reporter identity leaves the database';
end $$;

-- 3. Panne de l'envoi : le signalement de l'utilisateur est conservé.
update vault.decrypted_secrets set decrypted_secret = 'boom' where name = 'report_alert_url';
set role authenticated;
insert into public.content_reports (content_type, content_id, reason) values ('post', 'p2', 'spam');
reset role;
do $$ begin
  assert (select count(*) from public.content_reports) = 3, 'report lost when the alert fails';
end $$;

-- 4. Les clients ne peuvent pas exécuter la fonction (elle lit le Vault).
do $$ begin
  assert not has_function_privilege('authenticated', 'public.notify_content_report()', 'execute'), 'exposed';
  assert not has_function_privilege('anon', 'public.notify_content_report()', 'execute'), 'exposed';
end $$;

select 'content_report_alert: OK' as result;
