// Validateurs partagés des Edge Functions (red-team M1/M2/M4).
//
// M1 : toute validation d'entrée se fait AVANT le comptage du quota — un corps
//      malformé ne doit jamais brûler un crédit utilisateur.
// M2 : les rôles client sont limités à user/assistant (jamais system), et les
//      tailles sont bornées avant tout appel amont.
// M4 : les identifiants RevenueCat sont validés (UUID), et l'ordre temporel des
//      événements est vérifié pour qu'un RENEWAL en retard ne réactive pas un
//      abonnement expiré.

const MAX_MESSAGES = 30;
const MAX_TOTAL_CHARS = 24_000;
const MAX_SYSTEM_PROMPT_CHARS = 4_000;
const MAX_IMAGE_BASE64 = 7_000_000; // ~5 MB image

const ALLOWED_CHAT_ROLES = new Set(["user", "assistant"]);

export interface ChatBodyOk {
  ok: true;
  messages: { role: string; content: string }[];
  systemPrompt?: string;
}
export interface Fail {
  ok: false;
  error: string;
  status: number;
}
export type ValidationResult = ChatBodyOk | Fail;

export function validateChatBody(parsed: unknown): ValidationResult {
  const body = parsed as {
    messages?: unknown;
    systemPrompt?: unknown;
  } | null;
  const messages = body?.messages;
  if (!Array.isArray(messages) || messages.length === 0) {
    return { ok: false, error: "messages is required", status: 400 };
  }
  if (messages.length > MAX_MESSAGES) {
    return { ok: false, error: "Too many messages.", status: 413 };
  }

  const clean: { role: string; content: string }[] = [];
  let totalChars = 0;
  for (const m of messages) {
    const role = (m as { role?: unknown })?.role;
    const content = (m as { content?: unknown })?.content;
    // M2 : jamais un rôle system côté client — le prompt système vient du serveur.
    if (typeof role !== "string" || !ALLOWED_CHAT_ROLES.has(role)) {
      return { ok: false, error: "Invalid message role.", status: 400 };
    }
    if (typeof content !== "string" || content.length === 0) {
      return { ok: false, error: "Invalid message content.", status: 400 };
    }
    totalChars += content.length;
    if (totalChars > MAX_TOTAL_CHARS) {
      return { ok: false, error: "Conversation too long.", status: 413 };
    }
    clean.push({ role, content });
  }

  let systemPrompt: string | undefined;
  if (body?.systemPrompt !== undefined && body?.systemPrompt !== null) {
    if (typeof body.systemPrompt !== "string") {
      return { ok: false, error: "Invalid systemPrompt.", status: 400 };
    }
    if (body.systemPrompt.length > MAX_SYSTEM_PROMPT_CHARS) {
      return { ok: false, error: "systemPrompt too long.", status: 413 };
    }
    systemPrompt = body.systemPrompt;
  }

  return { ok: true, messages: clean, systemPrompt };
}

export interface ImagePayloadOk {
  ok: true;
  imageBase64: string;
}
export type ImageValidationResult = ImagePayloadOk | Fail;

/// M2 : borne la taille du corps AVANT `req.json()` (les corps chunkés sans
/// Content-Length passent ; la gateway Supabase reste la limite dure).
export function checkBodySize(req: Request, maxBytes: number): Fail | null {
  const declared = req.headers.get("content-length");
  if (declared && Number(declared) > maxBytes) {
    return { ok: false, error: "Request body too large.", status: 413 };
  }
  return null;
}

export function validateImagePayload(parsed: unknown): ImageValidationResult {
  const imageBase64 = (parsed as { imageBase64?: unknown } | null)?.imageBase64;
  if (typeof imageBase64 !== "string" || imageBase64.length === 0) {
    return { ok: false, error: "imageBase64 is required", status: 400 };
  }
  if (imageBase64.length > MAX_IMAGE_BASE64) {
    return { ok: false, error: "Image payload too large.", status: 413 };
  }
  // Base64 strict : refuser les données invalides AVANT de brûler le quota.
  if (!/^[A-Za-z0-9+/]*={0,2}$/.test(imageBase64) || imageBase64.length % 4 !== 0) {
    return { ok: false, error: "imageBase64 is not valid base64.", status: 400 };
  }
  return { ok: true, imageBase64 };
}

// --- M4 : webhook RevenueCat ---

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isUuid(value: string): boolean {
  return UUID_RE.test(value);
}

/// Comparaison à temps constant sans fuite de longueur (hachage des deux côtés
/// avant comparaison — l'ancien `safeEqual` renvoyait tôt sur les longueurs).
export async function constantTimeEqual(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [ha, hb] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b)),
  ]);
  const va = new Uint8Array(ha);
  const vb = new Uint8Array(hb);
  let diff = 0;
  for (let i = 0; i < va.length; i++) diff |= va[i] ^ vb[i];
  return diff === 0;
}

/// Vrai si l'événement est plus récent que le dernier traité.
/// Un RENEWAL en retard (horodatage antérieur) ne doit pas réactiver un
/// abonnement déjà expiré (red-team M4).
export function eventIsNewer(lastProcessedMs: number, eventMs: number | undefined): boolean {
  if (typeof eventMs !== "number" || !Number.isFinite(eventMs)) return false;
  return eventMs > lastProcessedMs;
}
