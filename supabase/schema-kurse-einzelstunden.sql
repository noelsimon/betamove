-- BETAMOVE — Schema-Erweiterung: Einzelstunden/Coaching-Angebote
-- ============================================================================
-- Baut auf schema.sql und schema-kursverwaltung.sql auf (müssen vorher
-- gelaufen sein). Rein additiv: fügt nur neue, optionale Spalten hinzu —
-- bestehende Kurse, Anmeldungen und Buchungen bleiben unverändert.
--
-- Neu:
--   * kurse.ist_einzelstunden: Kennzeichnet ein Angebot als Einzelstunden/
--     Coaching statt Gruppenkurs. Für solche Zeilen wird das bestehende
--     Feld `price` als PREIS PRO STUNDE interpretiert (kein neues Preisfeld
--     nötig) — die Website zeigt es dann als "X € / Std." an und die
--     Buchung fragt die gewünschte Stundenzahl ab statt die Personenzahl
--     als Preisfaktor zu nehmen.
--   * kursanmeldungen.stunden: gebuchte Stundenzahl bei einer solchen
--     Buchung (leer bei normalen Kursbuchungen).
--
-- So ausführen: Supabase-Dashboard -> SQL Editor -> New query -> diesen
-- kompletten Inhalt einfügen -> Run. Mehrfach ausführbar (IF NOT EXISTS).
-- ============================================================================

alter table public.kurse
  add column if not exists ist_einzelstunden boolean not null default false;

comment on column public.kurse.ist_einzelstunden is 'true = Einzelstunden/Coaching-Angebot; price ist dann der Preis PRO STUNDE statt Gesamtpreis';

alter table public.kursanmeldungen
  add column if not exists stunden integer;

alter table public.kursanmeldungen
  drop constraint if exists kursanmeldungen_stunden_pos;
alter table public.kursanmeldungen
  add constraint kursanmeldungen_stunden_pos check (stunden is null or stunden > 0);

comment on column public.kursanmeldungen.stunden is 'Gebuchte Stundenzahl bei einer Einzelstunden-Buchung (kurse.ist_einzelstunden) — sonst leer';
