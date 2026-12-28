-- Doublures minimales de l'environnement Supabase, pour une base de test jetable.
do $$ begin
  if to_regrole('anon') is null then create role anon; end if;
  if to_regrole('authenticated') is null then create role authenticated; end if;
end $$;

create schema auth;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable
  as $$ select current_setting('test.uid')::uuid $$;
grant usage on schema auth to authenticated;

create schema vault;
create table vault.decrypted_secrets (name text, decrypted_secret text);

create schema net;
create table net.calls (url text, body jsonb, headers jsonb);
create function net.http_post(
  url text, body jsonb default '{}', params jsonb default '{}',
  headers jsonb default '{}', timeout_milliseconds int default 5000
) returns bigint language plpgsql as $$
begin
  if http_post.url = 'boom' then raise exception 'pg_net unavailable'; end if;
  insert into net.calls values (http_post.url, http_post.body, http_post.headers);
  return 1;
end $$;
