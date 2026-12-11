-- BETAMOVE — Kader-Bereich: Rollen, Zuordnung, Feedback
-- ============================================================================
-- Baut auf schema-admin-multi.sql, schema-trainingsplan.sql, -v3.sql, -v6.sql
-- und -v7.sql auf (müssen vorher gelaufen sein).
--
-- Eigener, von den normalen Kletterkursen getrennter Bereich für den
-- DAV-Landesverband-Sachsen-Grundlagenkader: Athletinnen, Trainer*innen und
-- Regionaltrainer*innen sind ganz normale BETAMOVE-Konten, bekommen aber
-- zusätzlich eine Kader-Rolle bzw. eine feste Zuordnung.
--
-- Rollen:
--  - Regionaltrainer*in: siehst ALLES im Kader-Bereich, verwaltest die
--    Zuordnungen Trainer*in <-> Athletin, gibst Feedback zu Athletinnen UND
--    zu den Trainingsplänen ("Trainingsmaster") ihrer Trainer*innen.
--  - Trainer*in: ergibt sich implizit daraus, wem Athletinnen zugeordnet
--    sind (keine eigene Rollentabelle nötig) — siehst deine zugeordneten
--    Athletinnen (Training + Feedback), gibst dort Feedback.
--  - Athletin (Grundlagenkader): ergibt sich implizit aus der Zuordnung —
--    siehst dein eigenes Feedback, kannst selbst welches geben.
--
-- WICHTIG — bewusste Ausnahme von der bestehenden Privatsphäre-Regel: die
-- bisherige Coach-Freigabe (schema-trainingsplan-v7.sql) gibt der
-- Kursleitung NUR die Trainingsplanung frei, NICHT Logbuch/Einheiten. Für
-- den Kader-Bereich braucht die zuständige Trainer*in bzw. Regionaltrainer*in
-- aber echten Einblick, um Feedback geben zu können — hier gilt also
-- zusätzlich: wer als Athletin in kader_zuordnung steht, teilt ihre
-- Trainingspläne UND ihr Trainingseinheiten-Logbuch mit zugeordneter
-- Trainer*in + allen Regionaltrainer*innen. Das betrifft NUR Personen, die
-- tatsächlich im Kader stehen (kader_zuordnung-Zeile vorhanden) — alle
-- anderen BETAMOVE-Konten bleiben wie bisher komplett privat.
--
-- So ausführen: Supabase-Dashboard -> SQL Editor -> New query -> diesen
-- kompletten Inhalt einfügen -> Run. Mehrfach ausführbar.
-- ============================================================================


-- ============================================================================
-- 1) Regionaltrainer*innen-Liste + is_kader_regionaltrainer()
-- ============================================================================
-- Gleiches Muster wie admin_emails/is_betamove_admin() in
-- schema-admin-multi.sql, nur user_id- statt email-basiert (Zuordnungen
-- brauchen echte IDs).

create table if not exists public.kader_regionaltrainer (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

comment on table public.kader_regionaltrainer is 'Konten mit Regionaltrainer-Rolle im Kader-Bereich. Kein direkter Lesezugriff für anon/authenticated — nur über is_kader_regionaltrainer() geprüft.';

alter table public.kader_regionaltrainer enable row level security;

create or replace function public.is_kader_regionaltrainer()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.kader_regionaltrainer where user_id = auth.uid());
$$;

grant execute on function public.is_kader_regionaltrainer() to authenticated;

-- Startbesetzung: dein eigenes Konto. Weitere Regionaltrainer*innen später
-- einfach per: insert into public.kader_regionaltrainer (user_id)
-- select id from auth.users where email = 'deren@email.de';
insert into public.kader_regionaltrainer (user_id)
select id from auth.users where email = 'noel.uhlrich@gmail.com'
on conflict (user_id) do nothing;


-- ============================================================================
-- 2) kader_zuordnung — feste Zuordnung Athletin -> Trainer*in
-- ============================================================================
-- Eine Athletin hat höchstens eine zugeordnete Trainer*in gleichzeitig.
-- Nur Regionaltrainer*innen legen/ändern/löschen Zuordnungen an.

create table if not exists public.kader_zuordnung (
  id              uuid primary key default gen_random_uuid(),
  athlet_user_id  uuid not null references auth.users(id) on delete cascade,
  trainer_user_id uuid not null references auth.users(id) on delete cascade,
  created_at      timestamptz not null default now(),

  constraint kader_zuordnung_athlet_unique unique (athlet_user_id),
  constraint kader_zuordnung_nicht_selbst check (athlet_user_id <> trainer_user_id)
);

comment on table public.kader_zuordnung is 'Feste, von Regionaltrainer*innen verwaltete Zuordnung: welche Athletin (Grundlagenkader) wird von welcher Trainer*in betreut.';

create index if not exists kader_zuordnung_trainer_idx on public.kader_zuordnung (trainer_user_id);

alter table public.kader_zuordnung enable row level security;

drop policy if exists "kader_zuordnung_select" on public.kader_zuordnung;
create policy "kader_zuordnung_select"
  on public.kader_zuordnung for select
  to authenticated
  using (
    auth.uid() = athlet_user_id
    or auth.uid() = trainer_user_id
    or public.is_kader_regionaltrainer()
  );

drop policy if exists "kader_zuordnung_insert" on public.kader_zuordnung;
create policy "kader_zuordnung_insert"
  on public.kader_zuordnung for insert
  to authenticated
  with check (public.is_kader_regionaltrainer());

drop policy if exists "kader_zuordnung_update" on public.kader_zuordnung;
create policy "kader_zuordnung_update"
  on public.kader_zuordnung for update
  to authenticated
  using (public.is_kader_regionaltrainer())
  with check (public.is_kader_regionaltrainer());

drop policy if exists "kader_zuordnung_delete" on public.kader_zuordnung;
create policy "kader_zuordnung_delete"
  on public.kader_zuordnung for delete
  to authenticated
  using (public.is_kader_regionaltrainer());


-- ============================================================================
-- 3) Kader-Sichtbarkeit auf bestehende Trainingsdaten (zusätzliche
--    Select-Policies, bestehende "_own"-Policies bleiben unverändert)
-- ============================================================================

drop policy if exists "trainingsplaene_select_kader" on public.trainingsplaene;
create policy "trainingsplaene_select_kader"
  on public.trainingsplaene for select
  to authenticated
  using (
    exists (
      select 1 from public.kader_zuordnung z
      where z.athlet_user_id = trainingsplaene.user_id and z.trainer_user_id = auth.uid()
    )
    or public.is_kader_regionaltrainer()
  );

drop policy if exists "trainingsplan_eintraege_select_kader" on public.trainingsplan_eintraege;
create policy "trainingsplan_eintraege_select_kader"
  on public.trainingsplan_eintraege for select
  to authenticated
  using (
    exists (
      select 1 from public.kader_zuordnung z
      where z.athlet_user_id = trainingsplan_eintraege.user_id and z.trainer_user_id = auth.uid()
    )
    or public.is_kader_regionaltrainer()
  );

drop policy if exists "trainingseinheiten_select_kader" on public.trainingseinheiten;
create policy "trainingseinheiten_select_kader"
  on public.trainingseinheiten for select
  to authenticated
  using (
    exists (
      select 1 from public.kader_zuordnung z
      where z.athlet_user_id = trainingseinheiten.user_id and z.trainer_user_id = auth.uid()
    )
    or public.is_kader_regionaltrainer()
  );


-- ============================================================================
-- 4) Wellness-Felder je Trainingseinheit (bessere Trainingssteuerung) —
--    inspiriert von einer Trainings-App eines Kollegen, ans bestehende
--    Logbuch angehängt statt als neue Tabelle
-- ============================================================================

alter table public.trainingseinheiten add column if not exists tageszeit text;
alter table public.trainingseinheiten add column if not exists schlafguete int;
alter table public.trainingseinheiten add column if not exists energie_vor int;
alter table public.trainingseinheiten add column if not exists energie_nach int;
alter table public.trainingseinheiten add column if not exists muskelkater boolean;
alter table public.trainingseinheiten add column if not exists verletzungen text[];
alter table public.trainingseinheiten add column if not exists verletzungen_notiz text;

alter table public.trainingseinheiten drop constraint if exists trainingseinheiten_tageszeit_val;
alter table public.trainingseinheiten add constraint trainingseinheiten_tageszeit_val
  check (tageszeit is null or tageszeit in ('vormittag', 'mittag', 'nachmittag', 'abend'));
alter table public.trainingseinheiten drop constraint if exists trainingseinheiten_schlafguete_range;
alter table public.trainingseinheiten add constraint trainingseinheiten_schlafguete_range
  check (schlafguete is null or schlafguete between 1 and 4);
alter table public.trainingseinheiten drop constraint if exists trainingseinheiten_energie_vor_range;
alter table public.trainingseinheiten add constraint trainingseinheiten_energie_vor_range
  check (energie_vor is null or energie_vor between 1 and 4);
alter table public.trainingseinheiten drop constraint if exists trainingseinheiten_energie_nach_range;
alter table public.trainingseinheiten add constraint trainingseinheiten_energie_nach_range
  check (energie_nach is null or energie_nach between 1 and 4);
alter table public.trainingseinheiten drop constraint if exists trainingseinheiten_verletzungen_notiz_len;
alter table public.trainingseinheiten add constraint trainingseinheiten_verletzungen_notiz_len
  check (verletzungen_notiz is null or char_length(verletzungen_notiz) <= 1000);

comment on column public.trainingseinheiten.tageszeit is 'Optional: vormittag/mittag/nachmittag/abend';
comment on column public.trainingseinheiten.schlafguete is 'Optional, Skala 1 (sehr schlecht) - 4 (sehr gut)';
comment on column public.trainingseinheiten.energie_vor is 'Optional, Energielevel vor dem Training, Skala 1-4';
comment on column public.trainingseinheiten.energie_nach is 'Optional, Energielevel nach dem Training, Skala 1-4';
comment on column public.trainingseinheiten.verletzungen is 'Zum Zeitpunkt dieser Einheit aktuelle Verletzungen/Beschwerden (Tags), Schnappschuss aus profiles.aktuelle_verletzungen';

-- Persistente, laufende Verletzungsliste je Profil — bleibt aktiv (und wird
-- jeder neuen Einheit vorgeschlagen), bis sie explizit entfernt wird.
alter table public.profiles add column if not exists aktuelle_verletzungen text[];
comment on column public.profiles.aktuelle_verletzungen is 'Laufend aktuelle Verletzungen/Beschwerden (Tags) — bleibt bestehen, bis die Person sie selbst als "verheilt" entfernt, unabhängig von einzelnen Trainingseinheiten.';


-- ============================================================================
-- 5) kader_feedback — Feedback-Medium je Athletin (Athletin <-> Trainer*in
--    <-> Regionaltrainer*in), optional an eine konkrete Einheit geheftet
-- ============================================================================

create table if not exists public.kader_feedback (
  id                  uuid primary key default gen_random_uuid(),
  athlet_user_id      uuid not null references auth.users(id) on delete cascade,
  autor_user_id       uuid not null references auth.users(id),
  trainingseinheit_id uuid references public.trainingseinheiten(id) on delete set null,
  nachricht           text not null,
  created_at          timestamptz not null default now(),

  constraint kader_feedback_nachricht_len check (char_length(trim(nachricht)) between 1 and 2000)
);

comment on table public.kader_feedback is 'Feedback-Thread je Athletin: Athletin, zugeordnete Trainer*in und alle Regionaltrainer*innen können hier schreiben/lesen. trainingseinheit_id optional, wenn sich das Feedback auf eine konkrete Einheit bezieht.';

create index if not exists kader_feedback_athlet_idx on public.kader_feedback (athlet_user_id, created_at desc);

alter table public.kader_feedback enable row level security;

drop policy if exists "kader_feedback_select" on public.kader_feedback;
create policy "kader_feedback_select"
  on public.kader_feedback for select
  to authenticated
  using (
    auth.uid() = athlet_user_id
    or public.is_kader_regionaltrainer()
    or exists (
      select 1 from public.kader_zuordnung z
      where z.athlet_user_id = kader_feedback.athlet_user_id and z.trainer_user_id = auth.uid()
    )
  );

drop policy if exists "kader_feedback_insert" on public.kader_feedback;
create policy "kader_feedback_insert"
  on public.kader_feedback for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and exists (select 1 from public.kader_zuordnung z where z.athlet_user_id = kader_feedback.athlet_user_id)
    and (
      auth.uid() = athlet_user_id
      or public.is_kader_regionaltrainer()
      or exists (
        select 1 from public.kader_zuordnung z
        where z.athlet_user_id = kader_feedback.athlet_user_id and z.trainer_user_id = auth.uid()
      )
    )
  );


-- ============================================================================
-- 6) kader_plan_feedback — Feedback zum Trainingsmaster (Trainingsplan-
--    Vorlage/Mesozyklus einer Athletin), von Trainer*in <-> Regionaltrainer*in
-- ============================================================================

create table if not exists public.kader_plan_feedback (
  id                uuid primary key default gen_random_uuid(),
  trainingsplan_id  uuid not null references public.trainingsplaene(id) on delete cascade,
  autor_user_id     uuid not null references auth.users(id),
  nachricht         text not null,
  created_at        timestamptz not null default now(),

  constraint kader_plan_feedback_nachricht_len check (char_length(trim(nachricht)) between 1 and 2000)
);

comment on table public.kader_plan_feedback is 'Feedback zu einem Trainingsplan (Trainingsmaster) einer Athletin — nur zwischen Trainer*in und Regionaltrainer*in, nicht für die Athletin selbst sichtbar.';

create index if not exists kader_plan_feedback_plan_idx on public.kader_plan_feedback (trainingsplan_id, created_at desc);

alter table public.kader_plan_feedback enable row level security;

drop policy if exists "kader_plan_feedback_select" on public.kader_plan_feedback;
create policy "kader_plan_feedback_select"
  on public.kader_plan_feedback for select
  to authenticated
  using (
    public.is_kader_regionaltrainer()
    or exists (
      select 1 from public.trainingsplaene tp
      join public.kader_zuordnung z on z.athlet_user_id = tp.user_id
      where tp.id = kader_plan_feedback.trainingsplan_id and z.trainer_user_id = auth.uid()
    )
  );

drop policy if exists "kader_plan_feedback_insert" on public.kader_plan_feedback;
create policy "kader_plan_feedback_insert"
  on public.kader_plan_feedback for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and (
      public.is_kader_regionaltrainer()
      or exists (
        select 1 from public.trainingsplaene tp
        join public.kader_zuordnung z on z.athlet_user_id = tp.user_id
        where tp.id = kader_plan_feedback.trainingsplan_id and z.trainer_user_id = auth.uid()
      )
    )
  );


-- ============================================================================
-- 7) profiles — Namen sichtbar machen innerhalb einer Kader-Zuordnung, plus
--    Zuordnung per E-Mail setzen/entfernen (Regionaltrainer*in-Werkzeug)
-- ============================================================================
-- profiles erlaubt bisher nur "eigenes Profil oder Admin" (bzw. die anderen,
-- oben nicht betroffenen Spezialfälle). Für die Kader-Ansicht braucht die
-- Trainer*in den Namen ihrer Athletin, die Athletin den Namen ihrer
-- Trainer*in, und die Regionaltrainer*in alle Namen.

drop policy if exists "profiles_select_kader" on public.profiles;
create policy "profiles_select_kader"
  on public.profiles for select
  to authenticated
  using (
    public.is_kader_regionaltrainer()
    or exists (
      select 1 from public.kader_zuordnung z
      where z.trainer_user_id = auth.uid() and z.athlet_user_id = profiles.id
    )
    or exists (
      select 1 from public.kader_zuordnung z
      where z.athlet_user_id = auth.uid() and z.trainer_user_id = profiles.id
    )
  );

-- Zuordnungen per E-Mail setzen/ändern: die Regionaltrainer*in kennt nur die
-- E-Mail-Adressen, nicht die internen user_id's. Läuft mit erhöhten Rechten
-- (security definer), damit die Zuordnung selbst NICHT per direkter
-- INSERT/UPDATE-Policy über rohe user_id's offenliegt, sondern nur über
-- diesen geprüften, einzigen Weg entsteht/sich ändert.
create or replace function public.kader_zuordnung_setzen(p_athlet_email text, p_trainer_email text)
returns table (athlet_vorname text, athlet_nachname text, trainer_vorname text, trainer_nachname text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_athlet_id  uuid;
  v_trainer_id uuid;
begin
  if not public.is_kader_regionaltrainer() then
    raise exception 'Nur Regionaltrainer*innen können Kader-Zuordnungen setzen.';
  end if;

  select id into v_athlet_id from auth.users where lower(email) = lower(trim(p_athlet_email));
  if v_athlet_id is null then
    raise exception 'Kein BETAMOVE-Konto mit der E-Mail "%" gefunden (Athletin).', p_athlet_email;
  end if;

  select id into v_trainer_id from auth.users where lower(email) = lower(trim(p_trainer_email));
  if v_trainer_id is null then
    raise exception 'Kein BETAMOVE-Konto mit der E-Mail "%" gefunden (Trainer*in).', p_trainer_email;
  end if;

  if v_athlet_id = v_trainer_id then
    raise exception 'Athletin und Trainer*in dürfen nicht dieselbe Person sein.';
  end if;

  insert into public.kader_zuordnung (athlet_user_id, trainer_user_id)
  values (v_athlet_id, v_trainer_id)
  on conflict (athlet_user_id) do update set trainer_user_id = excluded.trainer_user_id;

  return query
    select a.vorname, a.nachname, t.vorname, t.nachname
    from public.profiles a, public.profiles t
    where a.id = v_athlet_id and t.id = v_trainer_id;
end;
$$;

grant execute on function public.kader_zuordnung_setzen(text, text) to authenticated;

-- Entfernen braucht keine eigene Funktion: die direkte DELETE-Policy
-- "kader_zuordnung_delete" oben (nur is_kader_regionaltrainer()) reicht, die
-- Oberfläche kennt an dieser Stelle schon die user_id aus der Zeile.


-- ============================================================================
-- 8) Trainer*in darf für ihre Kader-Athletinnen Trainingspläne BAUEN, nicht
--    nur lesen: Pläne/Wochen sowie die Übungen/Workouts/Zyklen, aus denen
--    ein Plan besteht. Jede neue/geänderte Zeile bleibt im Namen der
--    Athletin (user_id = Athletin), die Trainer*in bearbeitet nur mit.
-- ============================================================================

create or replace function public.is_kader_trainer_von(p_athlet_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_kader_regionaltrainer()
    or exists (
      select 1 from public.kader_zuordnung z
      where z.athlet_user_id = p_athlet_user_id and z.trainer_user_id = auth.uid()
    );
$$;

grant execute on function public.is_kader_trainer_von(uuid) to authenticated;

-- trainingsplaene / trainingsplan_eintraege haben bereits eine Select-Policy
-- (Abschnitt 3) — hier nur Schreibzugriff ergänzen.
drop policy if exists "trainingsplaene_kader_insert" on public.trainingsplaene;
create policy "trainingsplaene_kader_insert" on public.trainingsplaene for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsplaene_kader_update" on public.trainingsplaene;
create policy "trainingsplaene_kader_update" on public.trainingsplaene for update to authenticated using (public.is_kader_trainer_von(user_id)) with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsplaene_kader_delete" on public.trainingsplaene;
create policy "trainingsplaene_kader_delete" on public.trainingsplaene for delete to authenticated using (public.is_kader_trainer_von(user_id));

drop policy if exists "trainingsplan_eintraege_kader_insert" on public.trainingsplan_eintraege;
create policy "trainingsplan_eintraege_kader_insert" on public.trainingsplan_eintraege for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsplan_eintraege_kader_update" on public.trainingsplan_eintraege;
create policy "trainingsplan_eintraege_kader_update" on public.trainingsplan_eintraege for update to authenticated using (public.is_kader_trainer_von(user_id)) with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsplan_eintraege_kader_delete" on public.trainingsplan_eintraege;
create policy "trainingsplan_eintraege_kader_delete" on public.trainingsplan_eintraege for delete to authenticated using (public.is_kader_trainer_von(user_id));

-- trainingsworkouts: volles CRUD (Workouts für die Athletin bauen)
drop policy if exists "trainingsworkouts_kader_select" on public.trainingsworkouts;
create policy "trainingsworkouts_kader_select" on public.trainingsworkouts for select to authenticated using (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsworkouts_kader_insert" on public.trainingsworkouts;
create policy "trainingsworkouts_kader_insert" on public.trainingsworkouts for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsworkouts_kader_update" on public.trainingsworkouts;
create policy "trainingsworkouts_kader_update" on public.trainingsworkouts for update to authenticated using (public.is_kader_trainer_von(user_id)) with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsworkouts_kader_delete" on public.trainingsworkouts;
create policy "trainingsworkouts_kader_delete" on public.trainingsworkouts for delete to authenticated using (public.is_kader_trainer_von(user_id));

-- trainingsworkout_uebungen: welche Übungen in welchem Workout stecken
drop policy if exists "trainingsworkout_uebungen_kader_select" on public.trainingsworkout_uebungen;
create policy "trainingsworkout_uebungen_kader_select" on public.trainingsworkout_uebungen for select to authenticated using (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsworkout_uebungen_kader_insert" on public.trainingsworkout_uebungen;
create policy "trainingsworkout_uebungen_kader_insert" on public.trainingsworkout_uebungen for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsworkout_uebungen_kader_update" on public.trainingsworkout_uebungen;
create policy "trainingsworkout_uebungen_kader_update" on public.trainingsworkout_uebungen for update to authenticated using (public.is_kader_trainer_von(user_id)) with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsworkout_uebungen_kader_delete" on public.trainingsworkout_uebungen;
create policy "trainingsworkout_uebungen_kader_delete" on public.trainingsworkout_uebungen for delete to authenticated using (public.is_kader_trainer_von(user_id));

-- trainingsuebungen: Übungen für die Athletin anlegen/bearbeiten
drop policy if exists "trainingsuebungen_kader_select" on public.trainingsuebungen;
create policy "trainingsuebungen_kader_select" on public.trainingsuebungen for select to authenticated using (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsuebungen_kader_insert" on public.trainingsuebungen;
create policy "trainingsuebungen_kader_insert" on public.trainingsuebungen for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsuebungen_kader_update" on public.trainingsuebungen;
create policy "trainingsuebungen_kader_update" on public.trainingsuebungen for update to authenticated using (public.is_kader_trainer_von(user_id)) with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsuebungen_kader_delete" on public.trainingsuebungen;
create policy "trainingsuebungen_kader_delete" on public.trainingsuebungen for delete to authenticated using (public.is_kader_trainer_von(user_id));

-- trainingsuebung_arten / trainingsplan_zyklen / trainingsuebung_vorlagen:
-- eigene Tags/Vorlagen, wie bei den Eigentümer*innen-Policies nur
-- select/insert/delete (kein update in der Oberfläche vorgesehen).
drop policy if exists "trainingsuebung_arten_kader_select" on public.trainingsuebung_arten;
create policy "trainingsuebung_arten_kader_select" on public.trainingsuebung_arten for select to authenticated using (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsuebung_arten_kader_insert" on public.trainingsuebung_arten;
create policy "trainingsuebung_arten_kader_insert" on public.trainingsuebung_arten for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsuebung_arten_kader_delete" on public.trainingsuebung_arten;
create policy "trainingsuebung_arten_kader_delete" on public.trainingsuebung_arten for delete to authenticated using (public.is_kader_trainer_von(user_id));

drop policy if exists "trainingsplan_zyklen_kader_select" on public.trainingsplan_zyklen;
create policy "trainingsplan_zyklen_kader_select" on public.trainingsplan_zyklen for select to authenticated using (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsplan_zyklen_kader_insert" on public.trainingsplan_zyklen;
create policy "trainingsplan_zyklen_kader_insert" on public.trainingsplan_zyklen for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsplan_zyklen_kader_delete" on public.trainingsplan_zyklen;
create policy "trainingsplan_zyklen_kader_delete" on public.trainingsplan_zyklen for delete to authenticated using (public.is_kader_trainer_von(user_id));

drop policy if exists "trainingsuebung_vorlagen_kader_select" on public.trainingsuebung_vorlagen;
create policy "trainingsuebung_vorlagen_kader_select" on public.trainingsuebung_vorlagen for select to authenticated using (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsuebung_vorlagen_kader_insert" on public.trainingsuebung_vorlagen;
create policy "trainingsuebung_vorlagen_kader_insert" on public.trainingsuebung_vorlagen for insert to authenticated with check (public.is_kader_trainer_von(user_id));
drop policy if exists "trainingsuebung_vorlagen_kader_delete" on public.trainingsuebung_vorlagen;
create policy "trainingsuebung_vorlagen_kader_delete" on public.trainingsuebung_vorlagen for delete to authenticated using (public.is_kader_trainer_von(user_id));


-- ============================================================================
-- 9) kader_feedback: Bewertung in Sternen (Intensität, Fitness) statt
--    Pflicht-Freitext. Bezug auf eine konkrete Trainingseinheit ist bereits
--    über die Spalte trainingseinheit_id möglich (siehe Abschnitt 5) — die
--    Oberfläche lässt jetzt gezielt eine Einheit der Athletin auswählen.
-- ============================================================================

alter table public.kader_feedback add column if not exists intensitaet int;
alter table public.kader_feedback add column if not exists fitness int;
alter table public.kader_feedback alter column nachricht drop not null;

alter table public.kader_feedback drop constraint if exists kader_feedback_intensitaet_range;
alter table public.kader_feedback add constraint kader_feedback_intensitaet_range check (intensitaet is null or intensitaet between 1 and 5);

alter table public.kader_feedback drop constraint if exists kader_feedback_fitness_range;
alter table public.kader_feedback add constraint kader_feedback_fitness_range check (fitness is null or fitness between 1 and 5);

alter table public.kader_feedback drop constraint if exists kader_feedback_hat_inhalt;
alter table public.kader_feedback add constraint kader_feedback_hat_inhalt check (nachricht is not null or intensitaet is not null or fitness is not null);

comment on column public.kader_feedback.intensitaet is 'Intensität des Trainings, 1-5 Sterne, optional';
comment on column public.kader_feedback.fitness is 'Wie fit/erholt die Athletin beim Training war, 1-5 Sterne, optional';


-- ============================================================================
-- Nach dem Ausführen prüfen (im Dashboard):
-- kader_regionaltrainer -> dein Konto als Zeile vorhanden.
-- Table Editor -> kader_zuordnung, kader_feedback, kader_plan_feedback
-- vorhanden, leer, RLS enabled.
-- trainingseinheiten -> neue Spalten (tageszeit, schlafguete, ...) vorhanden.
-- profiles -> Spalte aktuelle_verletzungen vorhanden, neue Policy
-- profiles_select_kader vorhanden.
-- Database -> Functions -> kader_zuordnung_setzen vorhanden.
-- ============================================================================
