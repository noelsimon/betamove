// BETAMOVE — Edge Function: Kind-Zugang anlegen / Passwort zurücksetzen
// ============================================================================
// Wofür: sachsen-kader/kinder-verwalten.html ruft diese Function auf, wenn
// Eltern für ein Kind einen Zugang anlegen ("+ Neues Kind hinzufügen") oder
// dessen Passwort zurücksetzen ("Passwort zurücksetzen"). Kinder melden sich
// NUR mit Benutzername + Passwort an, ganz ohne eigene E-Mail-Adresse
// (siehe supabase/schema-eltern-kader.sql, Abschnitt 3) — technisch bekommt
// jedes Kind trotzdem ein echtes auth.users-Konto unter einer internen,
// nie angezeigten Platzhalter-E-Mail (<uuid>@kinder.betamove.invalid), damit
// ganz normale Row-Level-Security über auth.uid() funktioniert.
//
// Das Anlegen/Zurücksetzen braucht die Admin-API von Supabase Auth
// (auth.admin.createUser / updateUserById), die den SERVICE-ROLE-Key
// braucht — der darf NIE in den Browser. Deshalb läuft das ausschließlich
// hier, serverseitig, mit SUPABASE_SERVICE_ROLE_KEY (von Supabase automatisch
// als Umgebungsvariable bereitgestellt, kein zusätzliches Secret nötig —
// gleiches Muster wie supabase/functions/notify-trainerschein-erinnerung).
//
// Autorisierung: verify_jwt ist für diese Function aktiv (Supabase-Standard),
// d.h. die Plattform hat den Request schon als "von einem eingeloggten
// Konto" geprüft, BEVOR dieser Code läuft. Zusätzlich prüfen wir hier aber
// noch, dass genau DIESES Konto auch wirklich die Familie ist, der das
// angegebene Kind gehört — über einen zweiten Client, der die
// Authorization-Zeile der aufrufenden Person weiterreicht (nicht den
// Service-Role-Key), sodass ganz normal die RLS-Policies aus
// schema-eltern-kader.sql greifen. Eine fremde Familie oder eine Trainer*in
// kommt so nicht an dieses Werkzeug, selbst wenn sie das Kind lesen darf.
//
// Deploy: supabase functions deploy ek-kind-account
// ============================================================================

const SUPABASE_URL = Deno.env.get("SUPABASE_URL");
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY");

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

interface RequestBody {
  action?: "create" | "reset-password";
  kind_id?: string;
  username?: string;
  password?: string;
}

function normalizeUsername(raw: string): string {
  return raw.trim().toLowerCase();
}

function passwordIstGueltig(pw: string): boolean {
  return typeof pw === "string" && pw.length >= 6 && pw.length <= 72;
}

// Liest die user_id (JWT-Claim "sub") aus dem schon von der Plattform
// geprüften Authorization-Header — keine eigene Signaturprüfung nötig,
// die hat verify_jwt bereits erledigt, bevor dieser Code überhaupt läuft.
function subFromJwt(authHeader: string | null): string | null {
  if (!authHeader) return null;
  const token = authHeader.replace(/^Bearer\s+/i, "");
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  try {
    const payload = JSON.parse(atob(parts[1].replace(/-/g, "+").replace(/_/g, "/")));
    return typeof payload.sub === "string" ? payload.sub : null;
  } catch {
    return null;
  }
}

// Prüft über die RLS-Sicht der aufrufenden Person (nicht Service-Role), ob
// sie wirklich die Eltern des angegebenen Kindes ist.
async function istElternVonKind(callerAuthHeader: string, kindId: string): Promise<boolean> {
  const res = await fetch(
    `${SUPABASE_URL}/rest/v1/ek_kind?id=eq.${encodeURIComponent(kindId)}&select=id,familie_id`,
    {
      headers: {
        apikey: ANON_KEY ?? "",
        Authorization: callerAuthHeader,
      },
    },
  );
  if (!res.ok) return false;
  const rows = await res.json();
  if (!Array.isArray(rows) || rows.length !== 1 || !rows[0].familie_id) return false;

  const famRes = await fetch(
    `${SUPABASE_URL}/rest/v1/ek_familie?id=eq.${encodeURIComponent(rows[0].familie_id)}&select=id`,
    {
      headers: {
        apikey: ANON_KEY ?? "",
        Authorization: callerAuthHeader,
      },
    },
  );
  if (!famRes.ok) return false;
  const famRows = await famRes.json();
  // Trifft nur zu, wenn ek_familie_select diese Zeile für die aufrufende
  // Person zeigt — laut Policy nur, wenn eltern_user_id = ihre eigene ist.
  return Array.isArray(famRows) && famRows.length === 1;
}

async function adminFetch(path: string, init: RequestInit): Promise<Response> {
  return fetch(`${SUPABASE_URL}/auth/v1/admin${path}`, {
    ...init,
    headers: {
      apikey: SERVICE_ROLE_KEY ?? "",
      Authorization: `Bearer ${SERVICE_ROLE_KEY ?? ""}`,
      "Content-Type": "application/json",
      ...(init.headers ?? {}),
    },
  });
}

async function patchKindRow(kindId: string, fields: Record<string, unknown>): Promise<boolean> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/ek_kind?id=eq.${encodeURIComponent(kindId)}`, {
    method: "PATCH",
    headers: {
      apikey: SERVICE_ROLE_KEY ?? "",
      Authorization: `Bearer ${SERVICE_ROLE_KEY ?? ""}`,
      "Content-Type": "application/json",
      Prefer: "return=minimal",
    },
    body: JSON.stringify(fields),
  });
  return res.ok;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ ok: false, reason: "method_not_allowed" }, 405);
  }
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY || !ANON_KEY) {
    console.error("ek-kind-account: SUPABASE_URL/SUPABASE_SERVICE_ROLE_KEY/SUPABASE_ANON_KEY fehlen");
    return jsonResponse({ ok: false, reason: "missing_env" }, 500);
  }

  const authHeader = req.headers.get("Authorization");
  const callerId = subFromJwt(authHeader);
  if (!authHeader || !callerId) {
    return jsonResponse({ ok: false, reason: "unauthorized" }, 401);
  }

  let body: RequestBody;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ ok: false, reason: "invalid_json" }, 400);
  }

  const { action, kind_id } = body;
  if (!kind_id || (action !== "create" && action !== "reset-password")) {
    return jsonResponse({ ok: false, reason: "invalid_request" }, 400);
  }

  const darfBearbeiten = await istElternVonKind(authHeader, kind_id);
  if (!darfBearbeiten) {
    return jsonResponse({ ok: false, reason: "forbidden" }, 403);
  }

  if (!body.password || !passwordIstGueltig(body.password)) {
    return jsonResponse({ ok: false, reason: "invalid_password" }, 400);
  }

  if (action === "create") {
    const username = body.username ? normalizeUsername(body.username) : "";
    if (!/^[a-z0-9._-]{3,40}$/.test(username)) {
      return jsonResponse({ ok: false, reason: "invalid_username" }, 400);
    }

    const syntheticEmail = `${crypto.randomUUID()}@kinder.betamove.invalid`;
    const createRes = await adminFetch("/users", {
      method: "POST",
      body: JSON.stringify({
        email: syntheticEmail,
        password: body.password,
        email_confirm: true,
        user_metadata: { ek_kind_username: username },
      }),
    });

    if (!createRes.ok) {
      const errText = await createRes.text();
      console.error("ek-kind-account: Admin-createUser fehlgeschlagen:", errText);
      return jsonResponse({ ok: false, reason: "create_failed" }, 502);
    }

    const created = await createRes.json();
    const newUserId = created?.id ?? created?.user?.id;
    if (!newUserId) {
      console.error("ek-kind-account: Admin-createUser Antwort ohne user id:", created);
      return jsonResponse({ ok: false, reason: "create_failed" }, 502);
    }

    const patched = await patchKindRow(kind_id, {
      username,
      auth_user_id: newUserId,
      zugang_erstellt_am: new Date().toISOString(),
    });
    if (!patched) {
      // Konto wurde angelegt, aber ek_kind konnte nicht aktualisiert werden
      // (z.B. username schon vergeben) — Konto wieder aufräumen, damit kein
      // verwaistes auth.users-Konto ohne ek_kind-Verknüpfung übrig bleibt.
      await adminFetch(`/users/${newUserId}`, { method: "DELETE" });
      return jsonResponse({ ok: false, reason: "username_taken" }, 409);
    }

    return jsonResponse({ ok: true, username, password: body.password });
  }

  // action === "reset-password"
  const lookupRes = await fetch(
    `${SUPABASE_URL}/rest/v1/ek_kind?id=eq.${encodeURIComponent(kind_id)}&select=auth_user_id,username`,
    {
      headers: { apikey: SERVICE_ROLE_KEY, Authorization: `Bearer ${SERVICE_ROLE_KEY}` },
    },
  );
  const lookupRows = lookupRes.ok ? await lookupRes.json() : [];
  const authUserId = lookupRows?.[0]?.auth_user_id;
  if (!authUserId) {
    return jsonResponse({ ok: false, reason: "no_account_yet" }, 404);
  }

  const resetRes = await adminFetch(`/users/${authUserId}`, {
    method: "PUT",
    body: JSON.stringify({ password: body.password }),
  });
  if (!resetRes.ok) {
    const errText = await resetRes.text();
    console.error("ek-kind-account: Admin-updateUserById fehlgeschlagen:", errText);
    return jsonResponse({ ok: false, reason: "reset_failed" }, 502);
  }

  return jsonResponse({ ok: true, username: lookupRows[0].username, password: body.password });
});
