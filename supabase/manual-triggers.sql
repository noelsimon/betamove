-- BETAMOVE — Manuelle Trigger für E-Mail-Benachrichtigungen (Workaround)
-- ============================================================================
-- Wofür: Das Supabase-Dashboard-Feature "Database → Webhooks" liefert bei
-- diesem Projekt den Fehler "schema supabase_functions does not exist"
-- (bekannter Bug bei manchen Projekten, tritt unabhängig von aktivierten
-- Erweiterungen auf). Dieses Skript umgeht das komplett: Es legt die Trigger
-- direkt per SQL an, über die Erweiterung `pg_net` (Funktionen im Schema
-- `net`) — technisch macht das exakt dasselbe wie ein Database Webhook, nur
-- ohne den kaputten UI-Teil.
--
-- WICHTIG (v2 — Bugfix): Die erste Version dieses Skripts hatte einen
-- ernsten Fehler: Wenn `net.http_post` aus irgendeinem Grund einen Fehler
-- wirft (z.B. Berechtigungsproblem, Extension-Eigenheit), reißt das in
-- Postgres standardmäßig die GESAMTE Transaktion mit — also auch den
-- eigentlichen INSERT der Kursanmeldung/Kontaktanfrage selbst! Das darf nie
-- passieren (das war von Anfang an das Grundprinzip: ein E-Mail-Problem darf
-- eine echte Anmeldung niemals verhindern). Diese Version fängt jeden Fehler
-- beim HTTP-Aufruf ab (BEGIN … EXCEPTION … END) und schreibt ihn nur als
-- Datenbank-Warnung ins Log — der INSERT läuft in jedem Fall durch.
--
-- Falls du die v1 dieses Skripts schon einmal ausgeführt hattest: einfach
-- dieses (neue) Skript erneut komplett ausführen, "create or replace
-- function" überschreibt die alten, fehlerhaften Funktionen sauber.
--
-- Voraussetzung: Beide Edge Functions (notify-kursanmeldung,
-- notify-kontaktanfrage) müssen bereits mit dem echten Code deployt sein
-- (siehe EMAIL-SETUP.md Schritt 4) — dieses Skript ersetzt nur Schritt 5
-- ("Database Webhook einrichten").
--
-- WICHTIG (v3): Diese Version schickt zusätzlich ein geheimes, nur dem
-- Trigger und den Functions bekanntes Passwort mit (Header
-- "X-Webhook-Secret"), das die Functions jetzt prüfen. Das Passwort selbst
-- steht NICHT im Code (dieses Repo ist öffentlich), sondern liegt
-- verschlüsselt im Supabase Vault.
--
-- Einmalig VOR diesem Skript auszuführen (Werte durch dein eigenes, langes
-- Zufallspasswort ersetzen — z. B. aus dem Hinweis, den dir der
-- Programmierer separat gegeben hat):
--
--   select vault.create_secret('<DEIN-ZUFALLSPASSWORT>', 'webhook_secret');
--
-- Dasselbe Passwort zusätzlich bei Project Settings → Edge Functions →
-- Secrets als "WEBHOOK_SECRET" hinterlegen (wie RESEND_API_KEY), sonst lehnen
-- die Functions den Aufruf ab.
--
-- So ausführen: Supabase-Dashboard → SQL Editor → New query → diesen
-- kompletten Inhalt einfügen → Run.

create extension if not exists pg_net with schema extensions;

-- ============================================================================
-- 1) Trigger für kursanmeldungen -> notify-kursanmeldung
-- ============================================================================

create or replace function public.trg_fn_notify_kursanmeldung()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
    from vault.decrypted_secrets where name = 'webhook_secret' limit 1;
  begin
    perform net.http_post(
      url := 'https://nzmszupobienfwjaqcmw.supabase.co/functions/v1/notify-kursanmeldung',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer sb_publishable_X6iX2mVHFCD6wczKEAPnpA_gaWXFZuA',
        'X-Webhook-Secret', coalesce(v_secret, '')
      ),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'kursanmeldungen',
        'record', to_jsonb(NEW)
      )
    );
  exception when others then
    -- Niemals die Anmeldung selbst blockieren, egal was beim Mail-Trigger
    -- schiefgeht — nur als Warnung loggen (sichtbar in Postgres-Logs).
    raise warning 'trg_fn_notify_kursanmeldung: net.http_post fehlgeschlagen: %', sqlerrm;
  end;
  return NEW;
end;
$$;

drop trigger if exists trg_notify_kursanmeldung on public.kursanmeldungen;
create trigger trg_notify_kursanmeldung
  after insert on public.kursanmeldungen
  for each row execute function public.trg_fn_notify_kursanmeldung();

-- ============================================================================
-- 2) Trigger für kontaktanfragen -> notify-kontaktanfrage
-- ============================================================================

create or replace function public.trg_fn_notify_kontaktanfrage()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
    from vault.decrypted_secrets where name = 'webhook_secret' limit 1;
  begin
    perform net.http_post(
      url := 'https://nzmszupobienfwjaqcmw.supabase.co/functions/v1/notify-kontaktanfrage',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer sb_publishable_X6iX2mVHFCD6wczKEAPnpA_gaWXFZuA',
        'X-Webhook-Secret', coalesce(v_secret, '')
      ),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'kontaktanfragen',
        'record', to_jsonb(NEW)
      )
    );
  exception when others then
    raise warning 'trg_fn_notify_kontaktanfrage: net.http_post fehlgeschlagen: %', sqlerrm;
  end;
  return NEW;
end;
$$;

drop trigger if exists trg_notify_kontaktanfrage on public.kontaktanfragen;
create trigger trg_notify_kontaktanfrage
  after insert on public.kontaktanfragen
  for each row execute function public.trg_fn_notify_kontaktanfrage();

-- ============================================================================
-- 3) Trigger für kursanmeldungen (Teilnahme bestätigt) -> notify-teilnahme-bestaetigt
-- ============================================================================
-- Feuert nur, wenn teilnahme_bestaetigt von false auf true wechselt (nicht
-- bei jeder sonstigen Änderung der Buchung, z.B. Notiz oder Storno).

create or replace function public.trg_fn_notify_teilnahme_bestaetigt()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
    from vault.decrypted_secrets where name = 'webhook_secret' limit 1;
  begin
    perform net.http_post(
      url := 'https://nzmszupobienfwjaqcmw.supabase.co/functions/v1/notify-teilnahme-bestaetigt',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer sb_publishable_X6iX2mVHFCD6wczKEAPnpA_gaWXFZuA',
        'X-Webhook-Secret', coalesce(v_secret, '')
      ),
      body := jsonb_build_object(
        'type', 'UPDATE',
        'table', 'kursanmeldungen',
        'record', to_jsonb(NEW)
      )
    );
  exception when others then
    raise warning 'trg_fn_notify_teilnahme_bestaetigt: net.http_post fehlgeschlagen: %', sqlerrm;
  end;
  return NEW;
end;
$$;

drop trigger if exists trg_notify_teilnahme_bestaetigt on public.kursanmeldungen;
create trigger trg_notify_teilnahme_bestaetigt
  after update on public.kursanmeldungen
  for each row
  when (OLD.teilnahme_bestaetigt is distinct from NEW.teilnahme_bestaetigt and NEW.teilnahme_bestaetigt = true)
  execute function public.trg_fn_notify_teilnahme_bestaetigt();

-- ============================================================================
-- 4) Trigger für ek_psg_meldung -> notify-psg-meldung
-- ============================================================================
-- Meldung von Kindern an die PSG-Beauftragte (Sachsen-Grundlagenkader,
-- schema-eltern-kader.sql Abschnitt 20). Wie bei den anderen Triggern: ein
-- Fehler beim Mailversand darf die Meldung selbst niemals blockieren.

create or replace function public.trg_fn_notify_psg_meldung()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
    from vault.decrypted_secrets where name = 'webhook_secret' limit 1;
  begin
    perform net.http_post(
      url := 'https://nzmszupobienfwjaqcmw.supabase.co/functions/v1/notify-psg-meldung',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer sb_publishable_X6iX2mVHFCD6wczKEAPnpA_gaWXFZuA',
        'X-Webhook-Secret', coalesce(v_secret, '')
      ),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'ek_psg_meldung',
        'record', to_jsonb(NEW)
      )
    );
  exception when others then
    raise warning 'trg_fn_notify_psg_meldung: net.http_post fehlgeschlagen: %', sqlerrm;
  end;
  return NEW;
end;
$$;

drop trigger if exists trg_notify_psg_meldung on public.ek_psg_meldung;
create trigger trg_notify_psg_meldung
  after insert on public.ek_psg_meldung
  for each row execute function public.trg_fn_notify_psg_meldung();

-- ============================================================================
-- Hinweis zum Bearer-Token oben: das ist der öffentliche "publishable"/anon
-- Key (kein Geheimnis, siehe supabase/schema.sql) — er wird hier nur benutzt,
-- damit Supabase den Aufruf überhaupt als authentifizierte Anfrage annimmt
-- (das allein reicht NICHT als Schutz, siehe Hinweis oben zu v3 — den
-- eigentlichen Schutz übernimmt "X-Webhook-Secret"). Falls du deinen anon
-- key später einmal rotierst, muss er hier oben in allen drei Funktionen
-- (Zeile mit "Authorization") aktualisiert werden.
--
-- Test danach: linkes Hauptmenü -> Database -> Triggers sollte
-- "trg_notify_kursanmeldung", "trg_notify_kontaktanfrage" und
-- "trg_notify_teilnahme_bestaetigt" zeigen (grüner Haken = aktiv).
--
-- Falls eine Mail trotzdem nicht ankommt, der auslösende Vorgang selbst aber
-- funktioniert hat: Database -> Logs -> Postgres Logs nach "warning"
-- filtern, dort steht die genaue Fehlermeldung vom net.http_post-Aufruf. Für
-- die tatsächliche HTTP-Antwort (z.B. 401/404) stattdessen im SQL Editor
-- `select * from net._http_response order by id desc limit 5;` ausführen.
-- ============================================================================
