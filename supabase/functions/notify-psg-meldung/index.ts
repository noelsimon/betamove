// BETAMOVE — Edge Function: E-Mail-Benachrichtigung bei neuer PSG-Meldung
// ============================================================================
// Wofür: Wird von einem Postgres-Trigger (supabase/manual-triggers.sql)
// aufgerufen, sobald eine neue Zeile in `ek_psg_meldung` eingefügt wird
// (Event: INSERT) — ein Kind hat über den Sachsen-Grundlagenkader-Zugang
// eine Meldung an die PSG-Beauftragte (Prävention sexualisierte Gewalt)
// abgegeben.
//
// Verschickt eine einzige E-Mail AUSSCHLIESSLICH an die PSG-Beauftragte —
// bewusst KEINE Kopie an die Betreiberin/Kursleitung, damit dieser Meldeweg
// unabhängig von der sonstigen Kader-Leitung bleibt (die Zeile selbst ist in
// der App ohnehin für niemanden einsehbar, siehe schema-eltern-kader.sql
// Abschnitt 20).
//
// Einrichtung: siehe supabase/EMAIL-SETUP.md für RESEND_API_KEY und
// WEBHOOK_SECRET (gilt für alle notify-*-Functions). Zusätzlich hier nötig,
// sobald die echte Adresse feststeht:
//   supabase secrets set PSG_BEAUFTRAGTE_EMAIL=<echte-adresse>
// Bis dahin wird jede Meldung weiterhin ganz normal in der Tabelle
// gespeichert — nur der E-Mail-Versand bleibt aus (siehe Logs unten).
// ============================================================================

const PSG_BEAUFTRAGTE_EMAIL = Deno.env.get("PSG_BEAUFTRAGTE_EMAIL");

// Absenderadresse. Muss zu einer bei Resend verifizierten Domain gehören
// (siehe supabase/EMAIL-SETUP.md, Schritt 2).
const FROM_EMAIL = "BETAMOVE <info@betamove.de>";

const RESEND_API_KEY = Deno.env.get("RESEND_API_KEY");
const RESEND_API_URL = "https://api.resend.com/emails";

// Geteiltes Geheimnis zwischen dieser Function und dem Postgres-Trigger
// (supabase/manual-triggers.sql) — siehe dort für Details.
const WEBHOOK_SECRET = Deno.env.get("WEBHOOK_SECRET");

// Von Supabase automatisch gesetzt (siehe ek-kind-account/index.ts) — wird
// hier nur genutzt, um bei einer NICHT-anonymen Meldung den Namen des Kindes
// nachzuladen. Der Name landet damit ausschließlich in dieser einen E-Mail,
// nicht dauerhaft zusätzlich irgendwo gespeichert.
const SUPABASE_URL = Deno.env.get("SUPABASE_URL");
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

interface PsgMeldungRecord {
  id?: string;
  anonym: boolean;
  kind_id?: string | null;
  text: string;
  vorfall_datum?: string | null;
  created_at?: string;
}

interface DatabaseWebhookPayload {
  type?: string;
  table?: string;
  record?: PsgMeldungRecord;
  schema?: string;
  old_record?: unknown;
}

function escapeHtml(value: unknown): string {
  if (value === null || value === undefined) return "";
  return String(value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#039;");
}

function formatDateTime(iso?: string): string {
  if (!iso) return "—";
  try {
    return new Date(iso).toLocaleString("de-DE", {
      dateStyle: "medium",
      timeStyle: "short",
      timeZone: "Europe/Berlin",
    });
  } catch {
    return iso;
  }
}

function formatDate(isoDate?: string | null): string {
  if (!isoDate) return "keine Angabe";
  try {
    return new Date(isoDate + "T00:00:00").toLocaleDateString("de-DE", { dateStyle: "medium" });
  } catch {
    return isoDate;
  }
}

// Gemeinsamer E-Mail-Rahmen, analog zu den anderen notify-*-Functions.
function emailLayout(title: string, bodyHtml: string): string {
  return `
<!DOCTYPE html>
<html lang="de">
<head><meta charset="UTF-8"></head>
<body style="margin:0;padding:0;background:#f4f3f0;font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#1c1c1a;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f3f0;padding:32px 16px;">
    <tr>
      <td align="center">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#ffffff;border-radius:12px;overflow:hidden;">
          <tr>
            <td style="background:#1c1c1a;padding:24px 28px;">
              <span style="color:#ffffff;font-size:18px;font-weight:700;letter-spacing:0.02em;">BETAMOVE</span>
            </td>
          </tr>
          <tr>
            <td style="padding:28px;">
              <h1 style="margin:0 0 16px;font-size:20px;line-height:1.3;">${title}</h1>
              ${bodyHtml}
            </td>
          </tr>
          <tr>
            <td style="padding:18px 28px;background:#f4f3f0;font-size:12.5px;color:#6b6b66;">
              Diese E-Mail wurde automatisch vom Sachsen-Grundlagenkader-Zugang der BETAMOVE-Website versendet.
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`.trim();
}

function meldungEmailHtml(r: PsgMeldungRecord, kindName: string | null): string {
  const rows: Array<[string, string]> = [
    ["Meldende Person", r.anonym ? "Anonym" : escapeHtml(kindName || "(Name nicht ermittelbar)")],
    ["Vorfall am", formatDate(r.vorfall_datum)],
    ["Eingegangen am", formatDateTime(r.created_at)],
  ];

  const tableRows = rows
    .map(
      ([label, value]) => `
        <tr>
          <td style="padding:8px 12px;border-bottom:1px solid #eceae5;font-size:14px;color:#6b6b66;white-space:nowrap;vertical-align:top;">${label}</td>
          <td style="padding:8px 12px;border-bottom:1px solid #eceae5;font-size:14px;color:#1c1c1a;">${value}</td>
        </tr>`,
    )
    .join("");

  const body = `
    <p style="margin:0 0 16px;font-size:15px;color:#3a3a36;">Über den Sachsen-Grundlagenkader-Zugang ist eine neue Meldung eingegangen.</p>
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border-collapse:collapse;background:#faf9f7;border-radius:8px;overflow:hidden;">
      ${tableRows}
    </table>
    <p style="margin:20px 0 0;font-size:15px;color:#3a3a36;white-space:pre-wrap;">${escapeHtml(r.text)}</p>`;

  return emailLayout("Neue Meldung an die PSG-Beauftragte", body);
}

async function sendEmail(to: string, subject: string, html: string): Promise<{ ok: boolean; error?: string }> {
  if (!RESEND_API_KEY) {
    return { ok: false, error: "RESEND_API_KEY ist nicht als Secret gesetzt" };
  }
  try {
    const res = await fetch(RESEND_API_URL, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${RESEND_API_KEY}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        from: FROM_EMAIL,
        to: [to],
        subject,
        html,
      }),
    });
    if (!res.ok) {
      const text = await res.text();
      return { ok: false, error: `Resend antwortete mit Status ${res.status}: ${text}` };
    }
    return { ok: true };
  } catch (err) {
    return { ok: false, error: `Netzwerkfehler beim Resend-Aufruf: ${err instanceof Error ? err.message : String(err)}` };
  }
}

async function ladeKindName(kindId: string): Promise<string | null> {
  if (!SUPABASE_URL || !SERVICE_ROLE_KEY) return null;
  try {
    const res = await fetch(
      `${SUPABASE_URL}/rest/v1/ek_kind?id=eq.${encodeURIComponent(kindId)}&select=vorname,nachname`,
      { headers: { apikey: SERVICE_ROLE_KEY, Authorization: `Bearer ${SERVICE_ROLE_KEY}` } },
    );
    if (!res.ok) return null;
    const rows = await res.json();
    if (Array.isArray(rows) && rows[0]) {
      return `${rows[0].vorname} ${rows[0].nachname}`;
    }
    return null;
  } catch (err) {
    console.error("notify-psg-meldung: Konnte Namen zu kind_id nicht laden:", err);
    return null;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405 });
  }

  // Nur der eigene Postgres-Trigger darf diese Function auslösen.
  if (!WEBHOOK_SECRET || req.headers.get("X-Webhook-Secret") !== WEBHOOK_SECRET) {
    return new Response("Unauthorized", { status: 401 });
  }

  let payload: DatabaseWebhookPayload;
  try {
    payload = await req.json();
  } catch {
    console.error("notify-psg-meldung: Payload konnte nicht als JSON gelesen werden");
    return new Response(JSON.stringify({ ok: false, reason: "invalid_json" }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  const record = payload.record;
  if (!record || typeof record.text !== "string") {
    console.error("notify-psg-meldung: Payload enthält kein gültiges `record`", payload);
    return new Response(JSON.stringify({ ok: false, reason: "missing_record" }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  if (!PSG_BEAUFTRAGTE_EMAIL) {
    // Kein Fehlerfall im eigentlichen Sinn: die Meldung selbst ist bereits
    // sicher in ek_psg_meldung gespeichert, bevor diese Function überhaupt
    // aufgerufen wird — nur der Versand bleibt aus, bis die echte Adresse
    // als Secret gesetzt ist.
    console.error("notify-psg-meldung: PSG_BEAUFTRAGTE_EMAIL ist nicht als Secret gesetzt — Meldung bleibt vorerst unversendet, ist aber in ek_psg_meldung gespeichert.");
    return new Response(JSON.stringify({ ok: false, reason: "psg_email_not_configured" }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  let kindName: string | null = null;
  if (!record.anonym && record.kind_id) {
    kindName = await ladeKindName(record.kind_id);
  }

  const result = await sendEmail(
    PSG_BEAUFTRAGTE_EMAIL,
    "Neue Meldung an die PSG-Beauftragte (Sachsen-Grundlagenkader)",
    meldungEmailHtml(record, kindName),
  );
  if (!result.ok) {
    console.error("notify-psg-meldung: Versand fehlgeschlagen:", result.error);
  }

  return new Response(JSON.stringify({ ok: true, result }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});
