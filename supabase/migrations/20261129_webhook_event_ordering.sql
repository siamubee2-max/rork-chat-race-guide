-- M4 (red-team 2026-11-27) — NOT APPLIED. Review, then apply on the Purrly project.
--
-- Before: the RevenueCat webhook had no ordering guard, so a late RENEWAL
-- delivery could undo a processed EXPIRATION and re-activate a cancelled
-- subscription. It also 500'd on non-UUID app_user_id ($RCAnonymousID:…),
-- causing RevenueCat to retry forever.
--
-- This migration adds the per-user timestamp the webhook compares against:
-- events older than `last_revenuecat_event_ms` are ignored.

alter table public.profiles
  add column if not exists last_revenuecat_event_ms bigint not null default 0;

-- La colonne n'est écrite que par le webhook (service role) ; elle n'a pas
-- besoin d'être lisible ni inscriptible par les clients. On la retire
-- explicitement des grants colonne si des grants génériques existent.
revoke all on public.profiles from anon;
