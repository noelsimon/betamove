-- BETAMOVE — PSA-Prüftool: Test-Gurte löschen + Artikelnummern korrigieren
-- ============================================================================
-- Hintergrund: beim ersten echten Einsatz des Tools ist aufgefallen, dass ZWEI
-- Test-Einträge ("Edelrifd — Lola13" und "Ederid — Noba13", beide am 21.10.
-- angelegt, beide mit der Artikel-Nr. P-G-0001) in der echten Gurt-Liste
-- stecken. Dadurch beginnen die echten Gurte erst bei P-G-0002/0003 statt bei
-- P-G-0001 (wie in der Excel-Liste). Dieses Skript löscht genau diese zwei,
-- über ihre jeweils eigene, eindeutige ID identifizierten Test-Einträge und
-- nummeriert danach die übrigen Gurte neu durch, in der Reihenfolge, in der
-- sie angelegt wurden (also wieder ab P-G-0001).
--
-- Die beiden IDs wurden vorher per Vorschau-Abfrage bestätigt:
--   e2d37d72-7634-4879-8614-13461c5f0009  — "Edelrifd — Lola13"
--   b3b42e3d-061a-44d9-a453-b7f2d8598c8d  — "Ederid — Noba13"
--
-- WICHTIG — was dabei NICHT passiert:
-- * Prüfprotokolle (psa_pruefprotokoll) und Ausleihen (psa_ausleihe) hängen
--   technisch nicht an der Artikelnummer (materialnummer), sondern an der
--   internen, unsichtbaren ID des Gegenstands (material_id). Das Umnummerieren
--   ändert nur die Artikelnummer-Spalte bei den echten Gurten — ihre
--   Prüfungen bleiben exakt so bestehen, wie sie eingetragen wurden.
-- * Gelöscht werden ausschließlich diese zwei, über ihre feste ID
--   identifizierten Zeilen — keine Suche über Name/Nummer mehr, die war ja
--   genau das Problem (beide teilten sich P-G-0001). Deren eigene
--   (Test-)Prüfungen/Ausleihen werden mitgelöscht (per on delete cascade,
--   nur für diese zwei Zeilen) — alle anderen Gegenstände und deren
--   Prüfungen bleiben komplett unberührt.
-- * Es werden nur Gurte (Kategorie "Gurt", ist_psa=true) desselben Kontos und
--   derselben kunde_id wie die Test-Einträge neu nummeriert — andere
--   Kategorien (Helm, Seile, …) und anderes Material bleiben unangetastet.
--
-- So ausführen: den ganzen Block unten in Supabase-Dashboard -> SQL Editor ->
-- New query einfügen -> Run.
--
-- Mehrfach ausführbar: existieren diese beiden IDs nicht mehr (schon
-- gelöscht), meldet das Skript das und bricht kontrolliert ab, ohne etwas
-- zu verändern.
-- ============================================================================

do $$
declare
  v_ids        uuid[] := array['e2d37d72-7634-4879-8614-13461c5f0009', 'b3b42e3d-061a-44d9-a453-b7f2d8598c8d']::uuid[];
  v_gefunden   int;
  v_user_id    uuid;
  v_kunde_id   uuid;
  v_distinct_scopes int;
begin
  select count(*) into v_gefunden from public.psa_material where id = any(v_ids);

  if v_gefunden = 0 then
    raise notice 'Keine der beiden Test-IDs mehr vorhanden — nichts zu tun (vermutlich schon gelöscht).';
    return;
  end if;

  -- Sicherheitscheck: beide Zeilen müssen zum selben Konto/derselben
  -- kunde_id gehören, sonst stimmt etwas nicht mit den IDs — abbrechen.
  select count(distinct (user_id, kunde_id)) into v_distinct_scopes
  from public.psa_material where id = any(v_ids);

  if v_distinct_scopes > 1 then
    raise exception 'Sicherheits-Abbruch: die gefundenen Zeilen gehören zu unterschiedlichen Konten/Kunden — bitte manuell prüfen, es wurde nichts gelöscht.';
  end if;

  select user_id, kunde_id into v_user_id, v_kunde_id
  from public.psa_material where id = any(v_ids) limit 1;

  -- Löscht NUR diese zwei Gegenstände (und, per on delete cascade, nur
  -- deren eigene Prüfungen/Ausleihen — die aller anderen Gurte bleiben,
  -- weil jede Prüfung an ihre eigene material_id gebunden ist).
  delete from public.psa_material where id = any(v_ids);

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

  raise notice 'Beide Test-Einträge gelöscht (% Zeile(n) gefunden und entfernt), Gurte neu nummeriert.', v_gefunden;
end $$;


-- ============================================================================
-- Nach dem Ausführen prüfen (im Dashboard):
-- Table Editor -> psa_material -> Filter kategorie=Gurt, ist_psa=true ->
-- Artikelnummern laufen lückenlos ab P-G-0001, "Lola13"/"Noba13" sind weg.
-- Table Editor -> psa_pruefprotokoll -> Anzahl Zeilen unverändert bis auf
-- die der zwei gelöschten Test-Einträge.
-- ============================================================================
