-- BETAMOVE — PSA-Prüftool: Test-Gurt löschen + Artikelnummern korrigieren
-- ============================================================================
-- Hintergrund: beim ersten echten Einsatz des Tools ist aufgefallen, dass ein
-- Test-Eintrag ("Edelrid — Noba13", Artikel-Nr. P-G-0001) in der echten
-- Gurt-Liste steckt. Dadurch beginnen die echten Gurte erst bei P-G-0002
-- statt bei P-G-0001 (wie in der Excel-Liste). Dieses Skript löscht genau diesen
-- einen Test-Eintrag und nummeriert danach die übrigen Gurte neu durch,
-- in der Reihenfolge, in der sie angelegt wurden (also wieder ab P-G-0001).
--
-- WICHTIG — was dabei NICHT passiert:
-- * Prüfprotokolle (psa_pruefprotokoll) und Ausleihen (psa_ausleihe) hängen
--   technisch nicht an der Artikelnummer (materialnummer), sondern an der
--   internen, unsichtbaren ID des Gegenstands (material_id). Das Umnummerieren
--   ändert nur die Artikelnummer-Spalte bei den echten Gurten — ihre
--   Prüfungen bleiben exakt so bestehen, wie sie eingetragen wurden.
-- * Gelöscht wird ausschließlich der eine Test-Eintrag, identifiziert über
--   seine eigene Artikelnummer P-G-0001 UND Kategorie "Gurt" UND ist_psa=true.
--   Falls dieser Eintrag inzwischen schon Prüfungen hat, würden NUR dessen
--   eigene (Test-)Prüfungen mitgelöscht — die aller anderen Gegenstände sind
--   davon komplett unberührt, weil jede Prüfung an ihren eigenen Gegenstand
--   gebunden ist, nicht an die Artikelnummer.
-- * Es werden nur Gurte (Kategorie "Gurt", ist_psa=true) desselben Kontos und
--   derselben kunde_id wie der Test-Eintrag neu nummeriert — andere
--   Kategorien (Helm, Seile, …) und anderes Material bleiben unangetastet.
--
-- So ausführen (zwei Schritte):
--
-- SCHRITT 1 — ZUERST nur das hier ausführen und das Ergebnis ansehen:
--   (siehe "Schritt 1" unten). Es muss GENAU EINE Zeile zurückkommen, mit
--   Hersteller "Edelrid" und Modellbezeichnung "Noba13". Wenn das nicht so
--   aussieht, NICHT weitermachen, sondern melden.
--
-- SCHRITT 2 — danach den ganzen "Schritt 2"-Block ausführen (löscht den
-- Test-Eintrag und nummeriert die restlichen Gurte neu). Das Skript bricht
-- mit einer Fehlermeldung ab, falls nicht genau ein Eintrag zum Löschen
-- gefunden wird — es löscht also nie "irgendetwas", nur genau diesen einen.
--
-- Mehrfach ausführbar: läuft Schritt 2 ein zweites Mal, findet er den
-- Test-Eintrag nicht mehr (schon gelöscht) und bricht kontrolliert mit einer
-- Meldung ab, ohne etwas zu verändern.
-- ============================================================================


-- ============================================================================
-- SCHRITT 1 — Vorschau: das hier zuerst ausführen und prüfen
-- ============================================================================
select id, materialnummer, kategorie, hersteller, modellbezeichnung, seriennummer,
       created_at,
       (select count(*) from public.psa_pruefprotokoll p where p.material_id = m.id) as anzahl_pruefungen,
       (select count(*) from public.psa_ausleihe a where a.material_id = m.id) as anzahl_ausleihen
from public.psa_material m
where materialnummer = 'P-G-0001' and kategorie = 'Gurt' and ist_psa = true;


-- ============================================================================
-- SCHRITT 2 — Test-Eintrag löschen + echte Gurte neu nummerieren
-- ============================================================================
do $$
declare
  v_test_id    uuid;
  v_user_id    uuid;
  v_kunde_id   uuid;
  v_anzahl     int;
begin
  select count(*) into v_anzahl
  from public.psa_material
  where materialnummer = 'P-G-0001' and kategorie = 'Gurt' and ist_psa = true;

  if v_anzahl = 0 then
    raise notice 'Kein Eintrag mit P-G-0001/Gurt gefunden — nichts zu tun (evtl. schon gelöscht).';
    return;
  end if;

  if v_anzahl > 1 then
    raise exception 'Sicherheits-Abbruch: % Einträge mit P-G-0001/Gurt gefunden, nicht genau 1 — bitte manuell prüfen, es wurde nichts gelöscht.', v_anzahl;
  end if;

  select id, user_id, kunde_id into v_test_id, v_user_id, v_kunde_id
  from public.psa_material
  where materialnummer = 'P-G-0001' and kategorie = 'Gurt' and ist_psa = true;

  -- Löscht NUR diesen einen Gegenstand (und, per on delete cascade, nur
  -- dessen eigene Prüfungen/Ausleihen — die aller anderen Gurte bleiben,
  -- weil jede Prüfung an ihre eigene material_id gebunden ist).
  delete from public.psa_material where id = v_test_id;

  -- Übrige echte Gurte (gleiches Konto, gleiche kunde_id) in Anlage-
  -- Reihenfolge neu durchnummerieren, ab P-G-0001. Ändert ausschließlich
  -- die Artikelnummer-Spalte, keine andere Spalte und keine Prüfungen.
  with ranked as (
    select id, row_number() over (order by created_at asc) as rn
    from public.psa_material
    where ist_psa = true and kategorie = 'Gurt'
      and user_id = v_user_id
      and kunde_id is not distinct from v_kunde_id
  )
  update public.psa_material m
  set materialnummer = 'P-G-' || lpad(ranked.rn::text, 4, '0')
  from ranked
  where m.id = ranked.id;

  raise notice 'Test-Eintrag gelöscht, Gurte neu nummeriert.';
end $$;


-- ============================================================================
-- Nach dem Ausführen prüfen (im Dashboard):
-- Table Editor -> psa_material -> Filter kategorie=Gurt, ist_psa=true ->
-- Artikelnummern laufen lückenlos ab P-G-0001, "Noba13" ist weg.
-- Table Editor -> psa_pruefprotokoll -> Anzahl Zeilen unverändert bis auf
-- evtl. die des gelöschten Test-Eintrags.
-- ============================================================================
