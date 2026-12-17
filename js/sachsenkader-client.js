// BETAMOVE — Eltern-Plattform Sachsen-Grundlagenkader: Supabase-Client je Rolle
// ============================================================================
// Gleiches Projekt/Backend wie der Rest der Seite (js/supabase-config.js),
// aber auf den sachsen-kader/*-Seiten können auf demselben Gerät bis zu drei
// verschiedene Rollen gleichzeitig eingeloggt sein (z.B. ein Familien-Tablet,
// auf dem sowohl die Eltern als auch ein Kind ihren eigenen Zugang nutzen).
// Ein einzelner Supabase-Client speichert seine Session aber unter einem
// festen Storage-Key — zwei Rollen im selben Browser würden sich sonst
// gegenseitig ausloggen. Deshalb: ein eigener Client pro Rolle, mit eigenem
// storageKey, nach demselben Singleton-Muster wie js/supabase-client.js
// (ein Client pro Rolle UND Seite, nicht pro Aufruf).
//
// Rollen: 'eltern' und 'trainer' (beide: ganz normaler E-Mail-Login, siehe
// login.html) sowie 'kind' (Benutzername+Passwort, siehe
// supabase/schema-eltern-kader.sql Abschnitt 3 — technisch trotzdem ein
// normaler signInWithPassword()-Aufruf, nur mit einer intern aufgelösten
// Platzhalter-E-Mail statt der eingegebenen E-Mail-Adresse).
(function () {
  function looksLikePlaceholder(value) {
    return !value || /^DEINE?-SUPABASE/.test(String(value).trim());
  }

  const ROLLEN = ['eltern', 'trainer', 'kind'];
  const cache = {};

  function ekGetClient(rolle) {
    if (!ROLLEN.includes(rolle)) {
      throw new Error('ekGetClient: unbekannte Rolle "' + rolle + '" (erwartet: eltern/trainer/kind)');
    }
    if (cache[rolle]) return cache[rolle];

    const cfg = window.BETAMOVE_SUPABASE;
    if (!cfg || looksLikePlaceholder(cfg.url) || looksLikePlaceholder(cfg.anonKey)) {
      return { client: null, error: 'not_configured' };
    }
    if (!window.supabase || typeof window.supabase.createClient !== 'function') {
      return { client: null, error: 'sdk_missing' };
    }
    try {
      const client = window.supabase.createClient(cfg.url, cfg.anonKey, {
        auth: { storageKey: 'betamove-ek-' + rolle },
      });
      const result = { client, error: null };
      cache[rolle] = result;
      return result;
    } catch (e) {
      return { client: null, error: 'init_failed' };
    }
  }

  // Für die Kind-Login-Seite: Benutzername -> interne Platzhalter-E-Mail,
  // über die RPC ek_kind_login_lookup (siehe schema-eltern-kader.sql). Läuft
  // bewusst über den 'kind'-Client, aber VOR dem eigentlichen Login (RPC ist
  // für anon freigegeben).
  async function ekKindEmailFuerUsername(username) {
    const { client, error } = ekGetClient('kind');
    if (!client) return { email: null, error };
    const { data, error: rpcError } = await client.rpc('ek_kind_login_lookup', { p_username: username });
    if (rpcError) return { email: null, error: rpcError.message };
    return { email: data || null, error: data ? null : 'not_found' };
  }

  // Formatiert ein Date-Objekt als lokales Kalenderdatum "YYYY-MM-DD".
  // ACHTUNG: absichtlich NICHT d.toISOString().slice(0, 10) — das rechnet
  // zuerst auf UTC um. Deutschland liegt ganzjährig vor UTC (MEZ/MESZ), d.h.
  // ein lokales Datum um Mitternacht landet nach dieser Umrechnung auf dem
  // VORTAG — bei jedem einzigen so gebauten Termin/Trainingstag, nicht nur
  // nachts. Das war die Ursache dafür, dass neu angelegte Termine teils gar
  // nicht gespeichert wurden (enddatum < datum verletzte die DB-Prüfung).
  function ekDatumStr(d) {
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  }

  function ekHeute() {
    return ekDatumStr(new Date());
  }

  window.ekGetClient = ekGetClient;
  window.ekKindEmailFuerUsername = ekKindEmailFuerUsername;
  window.ekDatumStr = ekDatumStr;
  window.ekHeute = ekHeute;
})();
