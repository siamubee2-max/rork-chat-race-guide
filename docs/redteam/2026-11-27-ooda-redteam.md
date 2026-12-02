# Purrly — Red-team OODA report (2026-11-27)

Method: superpowers:systematic-debugging, Phase 1 only (root-cause investigation, **no fixes applied**).
Scope: `expo/`, `ios-native/` (the app being shipped), `supabase/`, CI. Static analysis + `tsc` + `expo lint`.

**Not done:** no dynamic testing, no Swift compile (no Xcode here), live Supabase project not queried.
Labels: **CONFIRMED** = read in code, mechanism is unambiguous. **PLAUSIBLE** = depends on live config I could not see.

## Negative results (hypotheses tested and refuted)
- No hardcoded secrets in tracked files, in git history (all commits scanned for JWTs), or in the committed `purrly-simulator.tar.gz` bundle.
- RevenueCat key IS wired (`project.yml` → `Info.plist` → `AppConfiguration`).
- `tsc --noEmit` on `expo/` is clean.
- Edge functions verify the JWT in code (`admin.auth.getUser`) and gate tier + expiry server-side; quota RPCs are atomic and revoked from `anon/authenticated`.

## Critical

### C1 — Access token is never refreshed: AI features die ~1 h after sign-in — CONFIRMED
- `AuthService.swift:92` writes the token to the Keychain **only inside `signIn`**. `KeychainStore.Key.refreshToken` exists but is never written. No `authStateChanges` listener exists anywhere (`grep` empty).
- `bootstrap()` (`AuthService.swift:55-70`) refreshes the SDK's *own* session but never rewrites the Keychain entry.
- Every network call reads the raw Keychain value: `ScanResultView:204`, `PhotoAnalyzerView:126`, `AssistantChatView:183`, `InsightsView:118`, `BehaviorView:130`, `CatPhotoBoothView:338`, `AuthService.deleteAccount:145`.
- Effect: once the JWT expires (Supabase default TTL 3600 s — **assumption**, check project setting) every call gets 401 → UI says "Connectez-vous…" while the user is still "logged in"; **account deletion fails** (App Store 5.1.1(v)). App Review passed because its session is short.
- Fix direction: stop copying tokens; call `try await client.auth.session` (auto-refreshes) at each call site, or persist on `authStateChanges`.

### C2 — Subscription self-grant depends on DB column privileges nobody has proven — PLAUSIBLE (critical if open)
- Server gates (`ai-chat`, `breed-scan`, `kie-generate`) trust `profiles.subscription_tier/expiry`.
- Expo **writes those columns from the client**: `expo/context/auth.tsx:46-52` (`update … tier 'pro'`) and `:158-164` (signup upsert). Any user can run the same call.
- The fix ("billing columns service-role-only") exists only in `supabase/isolation/01_schema.sql` ("apply to a FRESH project"); `SECURITY_RLS_REMEDIATION.md` says **NOT applied**. No migration in the repo revokes it on the live shared project.
- Contradiction: if the hardened grants ARE live, Expo's signup `upsert` (which writes `subscription_tier`) hits 42501. *Correction after reading `auth.tsx:154-180`:* it is swallowed — `signUp` still returns `success: true` after ~2 s of pointless retries, and the VIP `update` becomes a silent no-op. So it is not a visible signup failure.

> **UPDATE 2026-11-27 — live-DB verdict (catalogue output pasted by the owner; project `tqqpvxbmxetpkghuwwqa`; this session had no access and ran nothing).**
> - **`UPDATE` is closed:** `authenticated` can update `profiles.name` only. The self-grant via `update` described above does **not** work.
> - **Residual hole — `INSERT`:** `authenticated` can INSERT all columns incl. `subscription_tier/expiry`, and `profiles_insert_own` allows inserting one's own row. Root cause is in `01_schema.sql`: it revoked only `UPDATE`, so the default table-level INSERT grant survived (the live grants match the file exactly). Exploitable only for an account with **no** profile row (pre-trigger accounts, failed trigger, deleted profile) — the `handle_new_user` trigger normally pre-creates it. Whether the trigger is attached to `auth.users` is **not yet verified** (only the function was listed).
> - **`anon` holds INSERT/UPDATE on every column.** It is blocked only if RLS is enabled on `profiles` with no anon policy. Policies exist, but `relrowsecurity` was **not** in the pasted output → **unverified**. If RLS were off, the shipped anon key could rewrite any tier.
> - **Good:** the 3 `SECURITY DEFINER` functions are not executable by `anon`.
> - **Fix applied by the owner and VERIFIED (2026-11-27):** `supabase/migrations/20261127_profiles_revoke_billing_insert.sql` (+ same correction in `isolation/01_schema.sql`). The owner pasted the post-change `information_schema.column_privileges` output: no `anon` rows; `authenticated` INSERT = `email, id, name`; UPDATE = `name`. (This session could not run it itself — result relayed by the owner.) **C2 is closed for billing columns regardless of RLS state or trigger**, since column privileges apply independently of RLS.
> - **Still open (privacy/integrity, not billing):** if RLS is disabled on `profiles`, any authenticated user could read other users' rows (emails) and edit other users' `name`. Needs query (1) below.
> - **Queries (1) and (2) were executed live on 2026-12-02 — see C3 below.** `profiles` has RLS enabled; `auth.users` has only the expected `on_auth_user_created` trigger. Privacy/integrity risk (cross-user reads of `profiles`) is covered by RLS + column privileges (UPDATE = `name` only).
> - **C3:** `pg_policies` lists **only** `profiles` policies, so no `using(true)` co-tenant policies exist here (consistent with an isolated project). RLS-off tables cannot be excluded without query (1). No policies at all for `community_posts` / `community_events` / `discussion_*`: those tables are either absent, RLS-on-no-policy (locked), or RLS-off (open) — query (1) tells which. If absent/locked, the native community silently shows the fake sample content (H4).
- Related: VIP is decided client-side from `EXPO_PUBLIC_VIP_EMAILS` (inlined in the shipped bundle — contradicts the comment claiming it is hidden); with email confirmation off, signing up with a VIP address grants lifetime pro.

### C3 — Shared Supabase project: RLS-disabled / `using(true)` tables — VERIFIED LIVE + REMEDIATED (2026-12-02)
`SECURITY_RLS_REMEDIATION.md` listed tables with RLS off or wide open (anon key = full R/W), incl. `user_profiles`, `conversation_history`, `transactions`. The anon key ships in every client.

> **Live verification (2026-12-02, project `tqqpvxbmxetpkghuwwqa`):**
> - The tables named in the stale 2026-06-23 doc (`user_profiles`, `conversation_history`, `transactions`) **do not exist** in `public` on this project — the doc described a different state. The co-tenant fear is refuted here.
> - **Before remediation**, only 3 tables existed (`ai_daily_usage`, `kie_daily_usage`, `profiles`), all `relrowsecurity = true`; `auth.users` carries the single expected trigger `on_auth_user_created`. No RLS-off table, no `using(true)` policy.
> - **The 4 pending migrations were applied live** (`20261127_content_reports`, `20261127_post_likes`, `20261127_community_comments_messages`, `20261129_webhook_event_ordering`).
> - **After remediation**, all 7 `public` tables have `relrowsecurity = true`: `ai_daily_usage`, `community_comments`, `community_messages`, `community_post_likes`, `content_reports`, `kie_daily_usage`, `profiles`. Policies: `community_comments` 3, `community_messages` 2, `community_post_likes` 3, `content_reports` 1, `profiles` 3. Trigger `community_post_likes_count_trigger` enabled.
> - Column privileges on `profiles` re-verified (C2 pattern): `anon` has **none**; `authenticated` INSERT = `id, email, name`; UPDATE = `name` only — billing columns (`subscription_tier`, `subscription_expiry`, `last_revenuecat_event_ms`) stay read-only for clients. `last_revenuecat_event_ms bigint default 0` present (M4 ordering guard).
>
> *Method note:* the Playwright dashboard route was blocked at GitHub OAuth sign-in (no stored session, no credentials available to this agent); the same queries the dashboard SQL editor would run were executed through the Supabase CLI's authenticated channel against the same live project.*

## High

> **FIX SHIPPED for H1 + H2 (2026-11-27) — compiled and green; migration NOT YET APPLIED.** `ModerationStoreTests` (15 tests) was authored before the code. Verified after the fact on Xcode 26.5 / iOS 26.5 simulator: `xcodegen generate` (project.yml now preserves `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION`/`ITSAppUsesNonExemptEncryption` on regeneration — they were being dropped), full `PurrlyTests` run green incl. `ModerationStoreTests` (15) and `AuthTokenResolverTests` (4). Two compile errors surfaced and were fixed: `ReportSubmitting` is now `Sendable` (Swift 6 strict concurrency refused crossing `self.submitter` from the `@MainActor` store). Migration `20261127_content_reports.sql` **APPLIED live 2026-12-02**. Also fixed along the way: a **reported forum message stayed visible** (`DiscussionDetailView` filtered on `isBlocked` only, not `isHidden`).

### H1 — Reports go nowhere, UI claims they do — CONFIRMED
`ModerationStore.report()` (`:69-73`) only inserts an id into `UserDefaults` and shows "signalé à notre équipe, qui agira sous 24 h". No network call, no mailto; `supportEmail` is defined but referenced nowhere else. Misleading to users and fails the intent of Guideline 1.2 (act on reports within 24 h).

### H2 — Moderation bypass via name collision; blocking by display name — CONFIRMED
`ModerationMenuItems` hides Report/Block when `author != currentUserName`; display names are free text with no uniqueness (`profiles.name`, 1–100 chars). Set your name equal to a victim's → they cannot report/block you, and blocking "Marc" blocks every Marc. `author_name` is client-supplied on insert (`CommunityStore.addPost`), so impersonation is trivial.

### H3 — DMs and comments are local-only but presented as real — FIXED (2026-11-27)
~~`CommunityStore.sendMessage` (`:159-177`) and `addComment` (`:151-157`) never touch the network; `ConversationView` keeps messages in `@State`. A sent DM is never delivered and vanishes on dismiss.~~
> **Fix (TDD, red→green observed):** real delivery through new seams `CommentSyncing` and `DirectMessageSyncing`, backed by `supabase/migrations/20261127_community_comments_messages.sql` (`community_comments` public-to-authenticated, `community_messages` sender/recipient-only RLS). `ConversationView` reads messages from the store instead of `@State` (they survive dismissal); `PostDetailView` loads real comments on appear; failed sends surface `lastSyncError` instead of silent pretend-success. New tests `CommunityMessagingTests` (6) red before the fix, green after. Migration **APPLIED live 2026-12-02**.

### H4 — Fabricated "community" content shown as real — FIXED (2026-11-27)
~~`CommunityStore.load` catch → `loadSamples()` (`:61`); `DiscussionsStore.load` calls `loadSamples()` even on success with zero rows (`:46`). Users can reply/like fake "Léa/Marc" posts; writes then fail silently (`catch { /* keep local */ }`).~~
> **Fix (TDD, red→green observed on Xcode 26.5):** `loadSamples()` removed from both stores; a missing backend or a fetch failure now leaves the feed honestly empty, with explicit empty-state copy in `CommunityHubView` and `DiscussionsListView`. New seams `CommunityStore(client:)` / `DiscussionsStore(client:)` (also ends the per-access `SupabaseClient` construction, M8). New tests `CommunityStoreTests` (2) + `DiscussionsStoreTests` (1) red before the fix, green after. Writes still fail silently (H3/H5) — the sample posts that made those writes look real are gone.

### H5 — Likes can be inflated indefinitely + lost updates — FIXED (2026-11-27)
~~`toggleLike` (`:91-114`) writes an **absolute** `likes` value from the local copy; `isLiked` is never persisted (`load()` sets `false`), so each relaunch lets the same user add +1 again. Concurrent likes overwrite each other. Whether RLS lets non-authors UPDATE `community_posts` is unknown (table not in repo).~~
> **Fix (TDD, red→green observed):** per-user like state instead of an absolute counter. New seam `LikeSyncing` (`setLiked(postId:liked:)` + `likedPostIds()`) backed by `supabase/migrations/20261127_post_likes.sql` (PK `(post_id, user_id)` — a like is idempotent by construction; the counter on `community_posts.likes` is trigger-maintained, clients never write it). `load()` now restores `isLiked` from the server, so the same user's next tap *removes* the like instead of adding +1. New tests `CommunityLikeTests` (2) red before the fix, green after. Migration **APPLIED live 2026-12-02**.

## Medium
- **M1 Quota burned on bad/failed requests** — FIXED (2026-11-29). Quota (`check_and_increment_*`) is now consumed **after** validation in `ai-chat`, `breed-scan`, `kie-generate`; a malformed body, bad base64 or unknown preset is rejected before any credit is spent. `ai-chat:66-71`, `breed-scan:67-72`, `kie-generate:179-187` increment quota *before* validating input or calling upstream. Malformed body, bad base64, upstream 5xx → quota lost. `kie-generate` polls up to 60×3 s = 180 s; if the platform wall-clock limit is lower (PLAUSIBLE) the user gets an error and still pays the quota.
- **M2 `ai-chat` is a generic LLM proxy** — FIXED (2026-11-29). Shared `_shared/validation.ts`: role allow-list (`user`/`assistant` only — no injected `system`), `content` must be string, message/systemPrompt/image size caps, `checkBodySize` before `req.json()`. 12 node:test cases green (`_shared/validation.test.ts`). Client controls `systemPrompt` and per-message `role` (incl. `"system"`), `content` type unchecked, no body-size cap before `req.json()`. Cost is bounded only by per-account quota; signup is free.
- **M3 `delete-account` incomplete** — FIXED (2026-11-29). `delete-account` now also deletes `ai_daily_usage`, `community_comments`, `community_messages` (sender), `community_post_likes`, `content_reports` (reporter) before `deleteUser` — App Store 5.1.1(v) requirement.
- **M4 Webhook edge cases** — FIXED (2026-11-29). Non-UUID `app_user_id` ignored with 200 (no more 500 + RevenueCat retry storms); temporal ordering guard via `profiles.last_revenuecat_event_ms` (a late RENEWAL can no longer undo an EXPIRATION — migration `20261129_webhook_event_ordering.sql`, **APPLIED live 2026-12-02**); `safeEqual` replaced by SHA-256-hash-then-XOR comparison (no length leak).
- **M5 Debug backdoors compiled into Release** — FIXED (2026-11-29). `enterUITestMode()`, the `-uiTesting` bootstrap and the demo-premium fallbacks are all under `#if DEBUG`; in Release, `-uiTesting` grants nothing and the offline fallback reports `Service indisponible.` instead of signing in as premium. `fastlane/Snapfile` pinned to `configuration("Debug")` to keep the screenshot pipeline working. `AuthService.enterUITestMode()` (grants `.pro`) and `ModerationStore.init` (`-uiTesting` auto-accepts the UGC terms gate) are not under `#if DEBUG` (unlike `AppHTTP`). Offline "demo mode" (`client == nil`) signs in **any** credentials as `.premium` (`AuthService:77-88`, `41-52`) if Supabase config is ever missing/placeholder.
- **M6 UI premium ignores expiry** — FIXED (2026-11-29). New `UserProfile.isPremiumActive` mirrors the server gate (`tier.isPremium && expiry > Date()`); `syncEntitlements` uses it. Test fixtures set `subscriptionExpiry: .distantFuture` (server requires a valid expiry). `SubscriptionExpiryTests` (4) red before, green after. `SubscriptionTier.isPremium = self != .free`, `syncEntitlements` uses it; server gates check expiry → UI/server disagree after a missed EXPIRATION webhook.
- **M7 Client AI counter undercounts** — FIXED (2026-11-29). Counting centralized in a `CountingAISender` decorator wired in `AppEnvironment.aiChat`: every successful send — chat, insights, behavior, photo — consumes exactly one message. `AIUsageCountingTests` (3) red before, green after. `recordAIMessage()` only in `AssistantChatView`; `Insights`, `Behavior`, `PhotoAnalyzer` also hit `ai-chat` and burn the same 15/day server quota → "X remaining" is wrong.
- **M8 Data-layer smells** — FIXED (2026-11-29). `discussion_messages` query now bounded (`.limit(500)`); the per-access `SupabaseClient` construction was already ended by the H4 seams (`CommunityStore(client:)` / `DiscussionsStore(client:)`).
- **M9 Expo `onAuthStateChange` awaits Supabase calls inside the callback** (`auth.tsx`) — FIXED (2026-11-29). The Supabase work is dispatched out of the callback via `setTimeout(…, 0)` — the known supabase-js deadlock pitfall is gone. Expo `tsc --noEmit` clean.

## Low
- **CI `npm audit --omit=dev --audit-level=high`** — FIXED (2026-12-02) : 47 → **0 vulnérabilité en prod** (audit complet : 2 moderate dev-only, sans correctif disponible : `@expo/ngrok` (tunnel dev) et `uuid` (transitif, pas de release corrigée)). Actions : suppression des dépendances mortes `hono`/`@hono/trpc-server`, `npm audit fix`, overrides ciblés (`tar`, `image-size`, `undici` 6.29.1 — supprime aussi `@fastify/busboy`, `decode-uri-component` 0.5.1, `postcss` 8.5.34, `glob` 14.0.7 + `minimatch` 11.0.10 scopés aux paquets `@expo/*` pour ne pas casser `glob@7` de rimraf), `i18next` 25 → 26.7.2, `@rork-ai/toolkit-sdk` 0.2 → 0.4.5. Lint Expo : 13 erreurs → **0** (entités JSX échappées avec apostrophes typographiques, hook conditionnel de `camera.tsx` corrigé — vrai bug rules-of-hooks, `__dirname` annoté). `tsc --noEmit`, `security:check`, `expo config`, `metro.config.js` verts. Pas de CI du tout pour l'app Swift.
- ~~`expo/purrly-simulator.tar.gz` (32 MB build artifact) is tracked.~~ — FIXED (2026-12-02) : retiré du suivi git + `.gitignore`.
- ~~Legacy `expo/backend/hono.ts`~~ — FIXED (2026-12-02) : fichier supprimé (handler RevenueCat mort écrivant dans une table `users` inexistante ; rate limiter sur `X-Forwarded-For` spoofable ; mismatch middleware `/trpc/*`), avec sa dépendance `hono`/`@hono/trpc-server`. Résidu à traiter plus tard : `create-context.ts` construit un client **service-role** — avec un token absent, tout `publicProcedure` passe en bypass RLS (seul `hello` est public aujourd'hui).

## Bonus — client service-role tRPC + routes 500 (2026-12-02)
`backend/trpc/create-context.ts` construisait le client Supabase avec la **SERVICE_ROLE_KEY** : sans token, PostgREST recevait `Authorization: Bearer <service_key>` → rôle `service` → **RLS contournée** sur toute requête `publicProcedure`. Corrigé : clé anon + JWT de l'appelant (rôle `authenticated`, RLS appliquée ; sans JWT, rôle `anon`). Garde ajoutée dans `security-check.js`. Deux routes tRPC (`subscription.status`, `subscription.entitlements`) sélectionnaient `subscription_platform`/`subscription_entitlements` — colonnes **inexistantes** dans `profiles` — et renvoyaient 500 à chaque appel : réparées (retours par défaut honnêtes).

## Bonus — VIP client-side (2026-12-02)
Le mécanisme `EXPO_PUBLIC_VIP_EMAILS` (acté comme vulnérabilité dans C2 : liste inlinée dans le bundle, inscription sans confirmation d'email → auto-grant lifetime pro) est **supprimé** : `auth.tsx` n'écrit plus jamais `subscription_tier`/`subscription_expiry` (les privilèges colonnes C2 refusaient déjà ces écritures — l'upsert d'inscription incluant ces colonnes échouait même en entier, laissant le profil au trigger `handle_new_user()`). Le palier d'abonnement est désormais exclusivement serveur (webhook RevenueCat → edge function). `security-check.js` renforcé : toute écriture `subscription_(tier|expiry):` dans `context/auth.tsx` casse maintenant le contrôle (test négatif vérifié).

## Proposed Act order (needs your go-ahead — see notes)
1. **C1** token refresh (Swift) — biggest user-facing bug.
2. ~~**Verify C2/C3 read-only** on the live project~~ — DONE 2026-12-02: C3 verified live, 4 migrations applied. Remaining follow-up: remove client-side tier writes in Expo (`EXPO_PUBLIC_VIP_EMAILS` grants pro at signup).
3. **H1–H5** honest UGC: real report pipeline (table + edge function/email), id-based blocking, remove sample fallback, drop fake DMs or implement them, idempotent likes (table keyed `(post_id,user_id)`).
4. ~~**M1–M2** edge functions~~ — DONE 2026-11-29 (validate-then-count, role allow-list, size caps).
5. ~~**M5** gate debug paths with `#if DEBUG`~~ — DONE 2026-11-29 (also M3/M4/M6/M7/M8/M9).
6. Cheap wins: lint errors → CI green, drop tarball, delete dead `hono.ts` webhook.
