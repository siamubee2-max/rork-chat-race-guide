import { initTRPC, TRPCError } from "@trpc/server";
import { FetchCreateContextFnOptions } from "@trpc/server/adapters/fetch";
import { createClient } from "@supabase/supabase-js";
import superjson from "superjson";

const getRequiredServerEnv = (name: string): string => {
  const value = process.env[name]?.trim();

  if (!value) {
    throw new Error(`[tRPC] Missing required server environment variable: ${name}`);
  }

  return value;
};

// ---------------------------------------------------------------------------
// Supabase client — identité de l'appelant, JAMAIS service-role
// ---------------------------------------------------------------------------
// Red-team 2026-12-02 : ce module utilisait la SERVICE_ROLE_KEY comme clé de
// base. Sans token, PostgREST recevait `Authorization: Bearer <service_key>` →
// rôle `service` → RLS contournée sur toute requête `publicProcedure`. Le
// client tRPC agit désormais sous l'identité de l'appelant : clé anon + JWT
// utilisateur en header (rôle `authenticated`, RLS appliquée) ; sans JWT,
// rôle `anon` (RLS appliquée). Les opérations vraiment admin vivent dans les
// edge functions Supabase, qui vérifient le JWT et utilisent la service-role
// de façon légitime.
const supabaseUrl = getRequiredServerEnv("EXPO_PUBLIC_SUPABASE_URL");
const supabaseKey = getRequiredServerEnv("EXPO_PUBLIC_SUPABASE_ANON_KEY");

// OpenAI API key — server-side only, never sent to client
export const getOpenAIKey = (): string => {
  const key = process.env.OPENAI_API_KEY ?? "";
  if (!key) console.warn("[tRPC] OPENAI_API_KEY is not set");
  return key;
};

// Un client par requête pour porter le JWT de l'appelant. PostgREST résout le
// rôle depuis le header Authorization : JWT valide → `authenticated` (RLS),
// absent → `anon` (RLS). La clé anon reste dans `apikey`.
function makeSupabaseClient(accessToken?: string) {
  return createClient(supabaseUrl, supabaseKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
    global: accessToken
      ? { headers: { Authorization: `Bearer ${accessToken}` } }
      : undefined,
  });
}

// ---------------------------------------------------------------------------
// Context factory
// ---------------------------------------------------------------------------
export const createContext = async (opts: FetchCreateContextFnOptions) => {
  // Extract the Bearer token from the Authorization header (if present)
  const authHeader = opts.req.headers.get("Authorization") ?? "";
  const accessToken = authHeader.startsWith("Bearer ")
    ? authHeader.slice(7)
    : undefined;

  const supabase = makeSupabaseClient(accessToken);

  // If a token was provided, resolve the Supabase user
  let user: { id: string; email?: string } | null = null;
  if (accessToken) {
    const { data, error } = await supabase.auth.getUser(accessToken);
    if (!error && data.user) {
      user = { id: data.user.id, email: data.user.email };
    }
  }

  return {
    req: opts.req,
    supabase,
    user, // null when unauthenticated
  };
};

export type Context = Awaited<ReturnType<typeof createContext>>;

// ---------------------------------------------------------------------------
// tRPC instance
// ---------------------------------------------------------------------------
const t = initTRPC.context<Context>().create({
  transformer: superjson,
});

export const createTRPCRouter = t.router;

/** Open to everyone — no auth required */
export const publicProcedure = t.procedure;

/** Requires a valid Supabase session; throws UNAUTHORIZED otherwise */
export const protectedProcedure = t.procedure.use(({ ctx, next }) => {
  if (!ctx.user) {
    throw new TRPCError({
      code: "UNAUTHORIZED",
      message: "You must be signed in to perform this action.",
    });
  }
  return next({
    ctx: {
      ...ctx,
      // Narrow the type: user is guaranteed non-null here
      user: ctx.user,
    },
  });
});
