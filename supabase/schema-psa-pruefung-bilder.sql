-- BETAMOVE — PSA-Prüftool: Fotos an eine Prüfung anhängen
-- ============================================================================
-- Baut auf schema-psa-material.sql und schema-psa-verbindungen.sql auf
-- (müssen vorher gelaufen sein).
--
-- Bei einer Prüfung kann jetzt optional ein oder mehrere Fotos mit
-- abgespeichert werden — gedacht für Auffälligkeiten/Mängel, die man
-- dokumentieren möchte. Die Pfade liegen als Array in der neuen Spalte
-- bild_pfade; wie das Prüfprotokoll selbst (einfache "Unterschrift") gibt
-- es bewusst keine Update/Delete-Policy dafür — einmal mit der Prüfung
-- gespeichert, nicht nachträglich veränderbar.
--
-- Zugriff auf die Fotos folgt genau denselben Regeln wie auf das
-- Prüfprotokoll selbst: eigenes Konto (inkl. selbst verwaltetem
-- Kundenmaterial) ODER verbundene Sachkundige Person bei einem Kunden mit
-- eigenem Konto (siehe schema-psa-verbindungen.sql, Abschnitt 7).
--
-- So ausführen: Supabase-Dashboard -> SQL Editor -> New query -> diesen
-- kompletten Inhalt einfügen -> Run. Mehrfach ausführbar.
-- ============================================================================

alter table public.psa_pruefprotokoll add column if not exists bild_pfade text[];

alter table public.psa_pruefprotokoll drop constraint if exists psa_pruefprotokoll_bild_pfade_len;
alter table public.psa_pruefprotokoll add constraint psa_pruefprotokoll_bild_pfade_len
  check (bild_pfade is null or array_length(bild_pfade, 1) <= 6);

comment on column public.psa_pruefprotokoll.bild_pfade is 'Pfade im Storage-Bucket psa-pruefung-bilder, Format <material_id>/<dateiname>. Optional, max. 6 je Prüfung, nicht nachträglich änderbar.';


-- ============================================================================
-- Storage-Bucket (privat)
-- ============================================================================

insert into storage.buckets (id, name, public)
values ('psa-pruefung-bilder', 'psa-pruefung-bilder', false)
on conflict (id) do nothing;

-- Zugriff auf den Ordner <material_id>/... genau dann, wenn die Person auch
-- auf das Prüfprotokoll dieses Gegenstands zugreifen dürfte — eigenes Konto
-- oder verbundene Sachkundige Person. Bewusst NUR select + insert, keine
-- update/delete-Policy — einmal hochgeladen, nicht mehr veränderbar/löschbar
-- (wie das Prüfprotokoll selbst).

drop policy if exists "psa_pruefung_bilder_select" on storage.objects;
create policy "psa_pruefung_bilder_select"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'psa-pruefung-bilder'
    and exists (
      select 1 from public.psa_material m
      where m.id = (storage.foldername(name))[1]::uuid
        and (
          m.user_id = auth.uid()
          or exists (
            select 1 from public.psa_kunde_verbindungen v
            where v.kunde_user_id = m.user_id
              and v.sachkundiger_user_id = auth.uid()
              and m.kunde_id is null
          )
        )
    )
  );

drop policy if exists "psa_pruefung_bilder_insert" on storage.objects;
create policy "psa_pruefung_bilder_insert"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'psa-pruefung-bilder'
    and exists (
      select 1 from public.psa_material m
      where m.id = (storage.foldername(name))[1]::uuid
        and (
          m.user_id = auth.uid()
          or exists (
            select 1 from public.psa_kunde_verbindungen v
            where v.kunde_user_id = m.user_id
              and v.sachkundiger_user_id = auth.uid()
              and m.kunde_id is null
          )
        )
    )
  );


-- ============================================================================
-- Nach dem Ausführen prüfen (im Dashboard):
-- psa_pruefprotokoll -> Spalte bild_pfade vorhanden.
-- Storage -> Bucket "psa-pruefung-bilder" vorhanden, "Public" = aus.
-- ============================================================================
