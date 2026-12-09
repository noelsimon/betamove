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
--   e2d37d72-7634-4879-8614-13461c5f0009  — "Edelrifd — Lola13"  (eigenes Material, kunde_id = null)
--   b3b42e3d-061a-44d9-a453-b7f2d8598c8d  — "Ederid — Noba13"    (Material eines Kunden, eigener Nummernkreis)
--
-- Beide teilen sich zwar die Artikelnummer P-G-0001, aber in zwei getrennten
-- Nummernkreisen (eigenes Material vs. ein bestimmter Kunde — jede Liste
-- zählt für sich ab 0001). Das Skript löscht beide und nummeriert danach
-- JEDE der betroffenen Listen für sich neu durch.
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
-- * Es werden nur Gurte (Kategorie "Gurt", ist_psa=true) in genau den
--   Listen neu nummeriert, in denen die beiden Test-Einträge steckten
--   (eigenes Material UND/ODER die jeweilige Kundenliste) — andere
--   Kategorien (Helm, Seile, …), andere Kunden und anderes Material
--   bleiben unangetastet.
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
  v_scopes     jsonb;
  r            record;
begin
  select count(*) into v_gefunden from public.psa_material where id = any(v_ids);

  if v_gefunden = 0 then
    raise notice 'Keine der beiden Test-IDs mehr vorhanden — nichts zu tun (vermutlich schon gelöscht).';
    return;
  end if;

  -- Betroffene Listen (Konto + Kunde) VOR dem Löschen merken — es können
  -- bis zu zwei unterschiedliche sein (eigenes Material + ein Kunde),
  -- jede mit ihrem eigenen, unabhängigen Nummernkreis.
  select jsonb_agg(distinct jsonb_build_object('user_id', user_id, 'kunde_id', kunde_id))
    into v_scopes
  from public.psa_material where id = any(v_ids);

  -- Löscht NUR diese zwei Gegenstände (und, per on delete cascade, nur
  -- deren eigene Prüfungen/Ausleihen — die aller anderen Gurte bleiben,
  -- weil jede Prüfung an ihre eigene material_id gebunden ist).
  delete from public.psa_material where id = any(v_ids);

  -- Jede betroffene Liste für sich neu durchnummerieren (gleiches Konto,
  -- gleiche kunde_id), in Anlage-Reihenfolge, ab P-G-0001. Ändert
  -- ausschließlich die Artikelnummer-Spalte, keine andere Spalte und
  -- keine Prüfungen.
  for r in select * from jsonb_to_recordset(v_scopes) as x(user_id uuid, kunde_id uuid) loop
    with ranked as (
      select id, row_number() over (order by created_at asc) as rn
      from public.psa_material
      where ist_psa = true and kategorie = 'Gurt'
        and user_id = r.user_id
        and kunde_id is not distinct from r.kunde_id
    )
    update public.psa_material m
    set materialnummer = 'P-G-' || lpad(ranked.rn::text, 4, '0')
    from ranked
    where m.id = ranked.id;
  end loop;

  raise notice 'Beide Test-Einträge gelöscht, % betroffene Liste(n) neu nummeriert.', jsonb_array_length(v_scopes);
end $$;


-- ============================================================================
-- Nach dem Ausführen prüfen (im Dashboard):
-- Table Editor -> psa_material -> Filter kategorie=Gurt, ist_psa=true ->
-- Artikelnummern laufen lückenlos ab P-G-0001, "Lola13"/"Noba13" sind weg.
-- Table Editor -> psa_pruefprotokoll -> Anzahl Zeilen unverändert bis auf
-- die der zwei gelöschten Test-Einträge.
-- ============================================================================
