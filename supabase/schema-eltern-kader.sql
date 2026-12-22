-- BETAMOVE — Eltern-Plattform Sachsen-Grundlagenkader
-- ============================================================================
-- Eigenständiges, komplett getrenntes System neben dem bestehenden
-- Kader-Bereich aus schema-kader.sql. Dort melden sich Athletinnen mit ihrem
-- eigenen, normalen BETAMOVE-Konto (E-Mail) an. Hier geht es um jüngere
-- Kinder im Grundlagenkader, deren ELTERN das eigentliche BETAMOVE-/
-- Portal-Konto haben (E-Mail-Login), während die Kinder selbst einen
-- eigenen, leichtgewichtigen Zugang nur mit Benutzername + Passwort
-- bekommen (keine eigene E-Mail-Adresse).
--
-- Bewusst GETRENNT von kader_regionaltrainer / kader_zuordnung /
-- kader_feedback: andere Zielgruppe (Familien statt eigenständiger
-- Athletinnen), andere Zuordnungslogik (hier: echte Mehrfach-Zuordnung
-- Kind <-> mehrere Trainer*innen), eigene Tabellen mit Präfix "ek_"
-- (Eltern-Kader). Nichts hier verändert oder liest die bestehenden
-- kader_*-Tabellen.
--
-- Rollen:
--  - Eltern: eigenes BETAMOVE-Konto (E-Mail), verwalten ihre Kinder
--    (ek_kind), sehen Ankündigungen/Dokumente/Termine/Trainingspläne ihrer
--    Kinder, können der Trainerin schreiben (Direktnachricht), sehen den
--    Austausch Kind<->Trainer*in nur lesend mit.
--  - Kind: EIGENER Login nur mit Benutzername + Passwort (kein E-Mail-
--    Konto) — technisch trotzdem ein echtes auth.users-Konto mit einer
--    internen, nie angezeigten Platzhalter-E-Mail, damit RLS ganz normal
--    über auth.uid() funktioniert. Sieht den eigenen Trainingsplan, kann
--    im Austausch mit der zugeordneten Trainer*in selbst schreiben.
--  - Trainer*in: eigenes BETAMOVE-Konto (E-Mail), echte Mehrfach-Zuordnung
--    zu Kindern (ek_zuordnung, kein Unique wie bei kader_zuordnung).
--  - Regionaltrainer*in: Flag auf ek_trainer, sieht/verwaltet alles:
--    Zuordnungen, offene Registrierungen, Ankündigungen, Dokumente, Termine.
--
-- So ausführen: Supabase-Dashboard -> SQL Editor -> New query -> diesen
-- kompletten Inhalt einfügen -> Run. Mehrfach ausführbar.
-- ============================================================================


-- ============================================================================
-- 1) ek_trainer — Trainer*innen + Regionaltrainer*innen-Flag
-- ============================================================================

create table if not exists public.ek_trainer (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null unique references auth.users(id) on delete cascade,
  vorname           text not null,
  nachname          text not null,
  ist_regionaltrainer boolean not null default false,
  created_at        timestamptz not null default now()
);

comment on table public.ek_trainer is 'Trainer*innen und Regionaltrainer*innen der Eltern-Plattform Kader. Getrennt von kader_regionaltrainer/profiles.';

alter table public.ek_trainer enable row level security;

create or replace function public.ek_is_regionaltrainer()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.ek_trainer
    where user_id = auth.uid() and ist_regionaltrainer
  );
$$;

grant execute on function public.ek_is_regionaltrainer() to authenticated;

create or replace function public.ek_is_trainer()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.ek_trainer where user_id = auth.uid());
$$;

grant execute on function public.ek_is_trainer() to authenticated;

drop policy if exists "ek_trainer_select" on public.ek_trainer;
create policy "ek_trainer_select"
  on public.ek_trainer for select
  to authenticated
  using (true);
-- Grosszügig lesbar (jede Eltern-/Kind-/Trainer-Ansicht muss Trainernamen
-- anzeigen können, z.B. "Trainerin: Anja Krause"). Keine sensiblen Felder.

drop policy if exists "ek_trainer_insert_self" on public.ek_trainer;
create policy "ek_trainer_insert_self"
  on public.ek_trainer for insert
  to authenticated
  with check (user_id = auth.uid() and ist_regionaltrainer = false);
-- Ein neu registriertes Trainer-Konto legt sich selbst nur als normale*r
-- Trainer*in an. Das Regionaltrainer*in-Flag wird ausschliesslich manuell
-- im Dashboard gesetzt (siehe Hinweis unten) oder von einer bestehenden
-- Regionaltrainer*in (Policy darunter).

drop policy if exists "ek_trainer_update_regionaltrainer" on public.ek_trainer;
create policy "ek_trainer_update_regionaltrainer"
  on public.ek_trainer for update
  to authenticated
  using (public.ek_is_regionaltrainer())
  with check (public.ek_is_regionaltrainer());

-- Erste Regionaltrainer*in manuell setzen (einmalig, nach dem ersten echten
-- Trainer-Signup):
-- update public.ek_trainer set ist_regionaltrainer = true
-- where user_id = (select id from auth.users where email = 'deren@email.de');


-- ============================================================================
-- 2) ek_familie — ein Eltern-Konto pro Familie
-- ============================================================================

create table if not exists public.ek_familie (
  id              uuid primary key default gen_random_uuid(),
  eltern_user_id  uuid not null unique references auth.users(id) on delete cascade,
  name            text not null,
  created_at      timestamptz not null default now(),

  constraint ek_familie_name_len check (char_length(trim(name)) between 1 and 200)
);

comment on table public.ek_familie is 'Ein BETAMOVE-Konto (E-Mail-Login) pro Familie. Verwaltet eins oder mehrere ek_kind-Profile.';

alter table public.ek_familie enable row level security;

drop policy if exists "ek_familie_select" on public.ek_familie;
create policy "ek_familie_select"
  on public.ek_familie for select
  to authenticated
  using (
    eltern_user_id = auth.uid()
    or public.ek_is_regionaltrainer()
  );
-- Trainer*innen brauchen für ihre Ansicht nur den Namen des Kindes
-- (ek_kind), nicht die Familie direkt — daher keine Trainer-Klausel hier
-- nötig. Das vermeidet ausserdem eine Vorwärtsreferenz auf ek_kind/
-- ek_zuordnung, die an dieser Stelle im Skript noch nicht existieren.

drop policy if exists "ek_familie_insert_self" on public.ek_familie;
create policy "ek_familie_insert_self"
  on public.ek_familie for insert
  to authenticated
  with check (eltern_user_id = auth.uid());

drop policy if exists "ek_familie_update_self" on public.ek_familie;
create policy "ek_familie_update_self"
  on public.ek_familie for update
  to authenticated
  using (eltern_user_id = auth.uid())
  with check (eltern_user_id = auth.uid());


-- ============================================================================
-- 3) ek_kind — ein Profil pro Kind. Eigener Login über auth_user_id +
--    interne Platzhalter-E-Mail, gesetzt/zurückgesetzt NUR über die
--    ek-kind-account Edge Function (Service-Role, nie im Browser).
-- ============================================================================
-- familie_id ist anfangs NULL möglich: eine Regionaltrainer*in kann ein
-- Kind schon im Kader-Roster anlegen, bevor sich die Eltern registriert
-- haben (z.B. Übernahme aus einer Papierliste). Wird beim Registrieren
-- automatisch verknüpft (Namensabgleich) oder manuell über
-- ek_offene_registrierung aufgelöst.

create table if not exists public.ek_kind (
  id            uuid primary key default gen_random_uuid(),
  familie_id    uuid references public.ek_familie(id) on delete set null,
  vorname       text not null,
  nachname      text not null,
  username      text unique,
  auth_user_id  uuid unique references auth.users(id) on delete set null,
  zugang_erstellt_am timestamptz,
  einverstaendnis_am timestamptz,
  created_at    timestamptz not null default now(),

  constraint ek_kind_vorname_len check (char_length(trim(vorname)) between 1 and 100),
  constraint ek_kind_nachname_len check (char_length(trim(nachname)) between 1 and 100),
  constraint ek_kind_username_format check (username is null or username ~ '^[a-z0-9._-]{3,40}$')
);

comment on table public.ek_kind is 'Ein Kind im Grundlagenkader. username/auth_user_id werden erst gesetzt, wenn die Eltern über "Kinder verwalten" einen Zugang anlegen (ek-kind-account Edge Function).';

create index if not exists ek_kind_familie_idx on public.ek_kind (familie_id);

alter table public.ek_kind enable row level security;

create or replace function public.ek_is_eltern_von(p_kind_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.ek_kind k
    join public.ek_familie f on f.id = k.familie_id
    where k.id = p_kind_id and f.eltern_user_id = auth.uid()
  );
$$;

grant execute on function public.ek_is_eltern_von(uuid) to authenticated;

create or replace function public.ek_is_kind_selbst(p_kind_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.ek_kind where id = p_kind_id and auth_user_id = auth.uid()
  );
$$;

grant execute on function public.ek_is_kind_selbst(uuid) to authenticated;

-- ek_is_trainer_von() braucht ek_zuordnung (Abschnitt 4, Mehrfach-Zuordnung)
-- und wird daher erst dort definiert — ebenso die "ek_kind_select"-Policy,
-- die sie verwendet (siehe Ende von Abschnitt 4), um keine Vorwärtsreferenz
-- auf eine an dieser Stelle noch nicht existierende Tabelle zu erzeugen.

drop policy if exists "ek_kind_insert_regionaltrainer" on public.ek_kind;
create policy "ek_kind_insert_regionaltrainer"
  on public.ek_kind for insert
  to authenticated
  with check (public.ek_is_regionaltrainer());

drop policy if exists "ek_kind_update_eltern_claim" on public.ek_kind;
create policy "ek_kind_update_eltern_claim"
  on public.ek_kind for update
  to authenticated
  using (
    familie_id is null
    or public.ek_is_eltern_von(id)
    or public.ek_is_regionaltrainer()
  )
  with check (
    public.ek_is_regionaltrainer()
    or exists (select 1 from public.ek_familie f where f.id = ek_kind.familie_id and f.eltern_user_id = auth.uid())
  );
-- Erlaubt zwei Fälle: (a) Eltern "claimen" ein noch nicht verknüpftes Kind
-- beim Registrieren (vorher familie_id null, danach ihre eigene
-- ek_familie.id — with check erzwingt das), und (b) Eltern/Regionaltrainer*in
-- ändern ein bereits verknüpftes Kind (z.B. Username/Zugang).

-- username/auth_user_id/zugang_erstellt_am werden ausschliesslich von der
-- ek-kind-account Edge Function gesetzt (Service-Role, umgeht RLS) — die
-- obige Policy erlaubt Eltern zwar das UPDATE der Zeile grundsätzlich,
-- die Edge Function ist aber der einzige Weg, der auch das zugehörige
-- auth.users-Konto anlegt. Direkt per Client gesetzte username/auth_user_id
-- ohne echtes Konto wären zwar RLS-technisch möglich, aber sinnlos (kein
-- Login ohne echtes auth.users-Konto) — bewusst in Kauf genommen, um keine
-- zusätzliche Spalten-Policy-Komplexität einzuführen.

create or replace function public.ek_registrierung_kandidaten(p_namensteil text)
returns table (kind_id uuid, vorname text, nachname text)
language sql
stable
security definer
set search_path = public
as $$
  select id, vorname, nachname
  from public.ek_kind
  where familie_id is null
    and (vorname || ' ' || nachname) ilike '%' || trim(p_namensteil) || '%'
  limit 20;
$$;

comment on function public.ek_registrierung_kandidaten(text) is 'Für die Registrierungsseite: noch nicht verknüpfte Kader-Kinder zum Namensabgleich, ohne alle Spalten/Familien offenzulegen. Läuft VOR dem Signup, daher auch für anon freigegeben.';

grant execute on function public.ek_registrierung_kandidaten(text) to anon, authenticated;

create or replace function public.ek_kind_login_lookup(p_username text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select u.email
  from public.ek_kind k
  join auth.users u on u.id = k.auth_user_id
  where k.username = lower(trim(p_username));
$$;

comment on function public.ek_kind_login_lookup(text) is 'Für die Kind-Login-Seite: Benutzername -> interne Platzhalter-E-Mail, damit signInWithPassword() ganz normal aufgerufen werden kann. Gibt NIE das Passwort zurück, nur die E-Mail (oder null). Läuft VOR dem Login, daher auch für anon freigegeben.';

grant execute on function public.ek_kind_login_lookup(text) to anon, authenticated;


-- ============================================================================
-- 4) ek_zuordnung — echte Mehrfach-Zuordnung Kind <-> Trainer*in
-- ============================================================================
-- Bewusst KEIN unique(kind_id) wie bei kader_zuordnung: ein Kind kann
-- gleichzeitig mehrere Trainer*innen haben (z.B. Haupt- + Ko-Trainer*in).

create table if not exists public.ek_zuordnung (
  id          uuid primary key default gen_random_uuid(),
  kind_id     uuid not null references public.ek_kind(id) on delete cascade,
  trainer_id  uuid not null references public.ek_trainer(id) on delete cascade,
  created_at  timestamptz not null default now(),

  constraint ek_zuordnung_unique unique (kind_id, trainer_id)
);

comment on table public.ek_zuordnung is 'Mehrfach-Zuordnung: welche Trainer*in(nen) betreuen welches Kind. Nur von Regionaltrainer*innen verwaltet.';

create index if not exists ek_zuordnung_trainer_idx on public.ek_zuordnung (trainer_id);
create index if not exists ek_zuordnung_kind_idx on public.ek_zuordnung (kind_id);

alter table public.ek_zuordnung enable row level security;

-- Jetzt, wo ek_zuordnung existiert, kann ek_is_trainer_von() definiert und
-- die (vorher zurückgestellte) Select-Policy auf ek_kind ergänzt werden.

create or replace function public.ek_is_trainer_von(p_kind_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.ek_is_regionaltrainer()
    or exists (
      select 1 from public.ek_zuordnung z
      join public.ek_trainer t on t.id = z.trainer_id
      where z.kind_id = p_kind_id and t.user_id = auth.uid()
    );
$$;

grant execute on function public.ek_is_trainer_von(uuid) to authenticated;

drop policy if exists "ek_kind_select" on public.ek_kind;
create policy "ek_kind_select"
  on public.ek_kind for select
  to authenticated
  using (
    public.ek_is_eltern_von(id)
    or ek_kind.auth_user_id = auth.uid()
    or public.ek_is_trainer_von(id)
  );
-- Unverknüpfte Roster-Einträge (familie_id is null, noch kein Zugang) sind
-- für Eltern beim Registrieren nötig, um per Name zu matchen — das läuft
-- über die security-definer Funktion ek_registrierung_kandidaten(), nicht
-- über eine offene Select-Policy auf rohe Zeilen.

drop policy if exists "ek_zuordnung_select" on public.ek_zuordnung;
create policy "ek_zuordnung_select"
  on public.ek_zuordnung for select
  to authenticated
  using (
    public.ek_is_eltern_von(kind_id)
    or public.ek_is_kind_selbst(kind_id)
    or public.ek_is_trainer_von(kind_id)
  );

drop policy if exists "ek_zuordnung_insert" on public.ek_zuordnung;
create policy "ek_zuordnung_insert"
  on public.ek_zuordnung for insert
  to authenticated
  with check (public.ek_is_regionaltrainer());

drop policy if exists "ek_zuordnung_delete" on public.ek_zuordnung;
create policy "ek_zuordnung_delete"
  on public.ek_zuordnung for delete
  to authenticated
  using (public.ek_is_regionaltrainer());


-- ============================================================================
-- 5) ek_offene_registrierung — Eltern-Namensabgleich ohne Treffer
-- ============================================================================

create table if not exists public.ek_offene_registrierung (
  id                    uuid primary key default gen_random_uuid(),
  eltern_user_id        uuid not null references auth.users(id) on delete cascade,
  eltern_name           text not null,
  kind_name_eingegeben  text not null,
  status                text not null default 'offen',
  resolved_kind_id      uuid references public.ek_kind(id) on delete set null,
  created_at            timestamptz not null default now(),
  resolved_at           timestamptz,

  constraint ek_offene_registrierung_status check (status in ('offen', 'bestaetigt', 'abgelehnt'))
);

comment on table public.ek_offene_registrierung is 'Registrierungen, bei denen der eingegebene Kindname zu keinem freien ek_kind-Eintrag passt — wartet auf manuelle Bestätigung durch die Regionaltrainer*in.';

alter table public.ek_offene_registrierung enable row level security;

drop policy if exists "ek_offene_registrierung_select" on public.ek_offene_registrierung;
create policy "ek_offene_registrierung_select"
  on public.ek_offene_registrierung for select
  to authenticated
  using (eltern_user_id = auth.uid() or public.ek_is_regionaltrainer());

drop policy if exists "ek_offene_registrierung_insert" on public.ek_offene_registrierung;
create policy "ek_offene_registrierung_insert"
  on public.ek_offene_registrierung for insert
  to authenticated
  with check (eltern_user_id = auth.uid());

drop policy if exists "ek_offene_registrierung_update" on public.ek_offene_registrierung;
create policy "ek_offene_registrierung_update"
  on public.ek_offene_registrierung for update
  to authenticated
  using (public.ek_is_regionaltrainer())
  with check (public.ek_is_regionaltrainer());

create or replace function public.ek_offene_registrierung_bestaetigen(p_id uuid, p_kind_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_eltern_user_id uuid;
begin
  if not public.ek_is_regionaltrainer() then
    raise exception 'Nur Regionaltrainer*innen können offene Registrierungen bestätigen.';
  end if;

  select eltern_user_id into v_eltern_user_id
  from public.ek_offene_registrierung where id = p_id and status = 'offen';

  if v_eltern_user_id is null then
    raise exception 'Offene Registrierung % nicht gefunden oder bereits bearbeitet.', p_id;
  end if;

  update public.ek_kind
  set familie_id = (select id from public.ek_familie where eltern_user_id = v_eltern_user_id)
  where id = p_kind_id and familie_id is null;

  if not found then
    raise exception 'Kind % existiert nicht mehr oder ist bereits einer Familie zugeordnet.', p_kind_id;
  end if;

  update public.ek_offene_registrierung
  set status = 'bestaetigt', resolved_kind_id = p_kind_id, resolved_at = now()
  where id = p_id;
end;
$$;

grant execute on function public.ek_offene_registrierung_bestaetigen(uuid, uuid) to authenticated;


-- ============================================================================
-- 6) ek_ankuendigung + Kommentare, ek_direktnachricht (Kommunikation.dc.html)
-- ============================================================================

create table if not exists public.ek_ankuendigung (
  id                uuid primary key default gen_random_uuid(),
  autor_trainer_id  uuid not null references public.ek_trainer(id) on delete cascade,
  titel             text not null,
  text              text not null,
  created_at        timestamptz not null default now(),

  constraint ek_ankuendigung_titel_len check (char_length(trim(titel)) between 1 and 200),
  constraint ek_ankuendigung_text_len check (char_length(trim(text)) between 1 and 5000)
);

comment on table public.ek_ankuendigung is 'Ankündigungen der Regionaltrainer*in an alle Familien.';

alter table public.ek_ankuendigung enable row level security;

drop policy if exists "ek_ankuendigung_select" on public.ek_ankuendigung;
create policy "ek_ankuendigung_select"
  on public.ek_ankuendigung for select
  to authenticated
  using (true);
-- Für alle Eltern/Kinder/Trainer*innen sichtbar — keine Kader-weite
-- Ankündigung ist familienspezifisch.

drop policy if exists "ek_ankuendigung_insert" on public.ek_ankuendigung;
create policy "ek_ankuendigung_insert"
  on public.ek_ankuendigung for insert
  to authenticated
  with check (public.ek_is_regionaltrainer());

create table if not exists public.ek_ankuendigung_kommentar (
  id              uuid primary key default gen_random_uuid(),
  ankuendigung_id uuid not null references public.ek_ankuendigung(id) on delete cascade,
  familie_id      uuid not null references public.ek_familie(id) on delete cascade,
  text            text not null,
  created_at      timestamptz not null default now(),

  constraint ek_ankuendigung_kommentar_len check (char_length(trim(text)) between 1 and 2000)
);

comment on table public.ek_ankuendigung_kommentar is 'Eltern-Kommentare unter einer Ankündigung.';

alter table public.ek_ankuendigung_kommentar enable row level security;

drop policy if exists "ek_ankuendigung_kommentar_select" on public.ek_ankuendigung_kommentar;
create policy "ek_ankuendigung_kommentar_select"
  on public.ek_ankuendigung_kommentar for select
  to authenticated
  using (true);

drop policy if exists "ek_ankuendigung_kommentar_insert" on public.ek_ankuendigung_kommentar;
create policy "ek_ankuendigung_kommentar_insert"
  on public.ek_ankuendigung_kommentar for insert
  to authenticated
  with check (
    exists (select 1 from public.ek_familie f where f.id = familie_id and f.eltern_user_id = auth.uid())
  );

create table if not exists public.ek_direktnachricht (
  id            uuid primary key default gen_random_uuid(),
  familie_id    uuid not null references public.ek_familie(id) on delete cascade,
  trainer_id    uuid not null references public.ek_trainer(id) on delete cascade,
  autor_user_id uuid not null references auth.users(id),
  text          text not null,
  created_at    timestamptz not null default now(),

  constraint ek_direktnachricht_len check (char_length(trim(text)) between 1 and 2000)
);

comment on table public.ek_direktnachricht is 'Direktnachrichten-Thread zwischen einer Familie und der Regionaltrainer*in.';

create index if not exists ek_direktnachricht_familie_idx on public.ek_direktnachricht (familie_id, created_at);

alter table public.ek_direktnachricht enable row level security;

drop policy if exists "ek_direktnachricht_select" on public.ek_direktnachricht;
create policy "ek_direktnachricht_select"
  on public.ek_direktnachricht for select
  to authenticated
  using (
    exists (select 1 from public.ek_familie f where f.id = familie_id and f.eltern_user_id = auth.uid())
    or public.ek_is_regionaltrainer()
  );

drop policy if exists "ek_direktnachricht_insert" on public.ek_direktnachricht;
create policy "ek_direktnachricht_insert"
  on public.ek_direktnachricht for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and (
      exists (select 1 from public.ek_familie f where f.id = familie_id and f.eltern_user_id = auth.uid())
      or public.ek_is_regionaltrainer()
    )
  );


-- ============================================================================
-- 7) ek_dokument + Lese-Quittungen (Dokumente.dc.html)
-- ============================================================================
-- Die eigentliche Datei liegt im Supabase-Storage-Bucket "ek-dokumente"
-- (im Dashboard einmalig anlegen, privat/nicht-öffentlich); diese Tabelle
-- hält nur die Metadaten + den Storage-Pfad.

create table if not exists public.ek_dokument (
  id                uuid primary key default gen_random_uuid(),
  titel             text not null,
  kategorie         text not null,
  dateipfad         text not null,
  dateityp          text,
  dateigroesse_kb   integer,
  hochgeladen_von   uuid not null references public.ek_trainer(id),
  created_at        timestamptz not null default now(),

  constraint ek_dokument_titel_len check (char_length(trim(titel)) between 1 and 200),
  constraint ek_dokument_kategorie check (kategorie in ('anmeldung', 'info', 'einverstaendnis'))
);

comment on table public.ek_dokument is 'Dokumente der Regionaltrainer*in (Ausschreibungen, Infos, Einverständniserklärungen). Datei selbst im Storage-Bucket ek-dokumente.';

alter table public.ek_dokument enable row level security;

drop policy if exists "ek_dokument_select" on public.ek_dokument;
create policy "ek_dokument_select"
  on public.ek_dokument for select
  to authenticated
  using (true);

drop policy if exists "ek_dokument_insert" on public.ek_dokument;
create policy "ek_dokument_insert"
  on public.ek_dokument for insert
  to authenticated
  with check (public.ek_is_regionaltrainer());

drop policy if exists "ek_dokument_delete" on public.ek_dokument;
create policy "ek_dokument_delete"
  on public.ek_dokument for delete
  to authenticated
  using (public.ek_is_regionaltrainer());

-- Storage-RLS für den Bucket "ek-dokumente" (muss im Dashboard einmalig als
-- privater Bucket angelegt werden, siehe Hinweis am Ende dieser Datei).
-- Ohne diese Policies blockt Supabase Storage jeden Zugriff per Default,
-- obwohl ek_dokument selbst schon passende Policies hat.
drop policy if exists "ek_dokumente_storage_select" on storage.objects;
create policy "ek_dokumente_storage_select"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'ek-dokumente');

drop policy if exists "ek_dokumente_storage_insert" on storage.objects;
create policy "ek_dokumente_storage_insert"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'ek-dokumente' and public.ek_is_regionaltrainer());

drop policy if exists "ek_dokumente_storage_delete" on storage.objects;
create policy "ek_dokumente_storage_delete"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'ek-dokumente' and public.ek_is_regionaltrainer());

create table if not exists public.ek_dokument_gelesen (
  dokument_id uuid not null references public.ek_dokument(id) on delete cascade,
  familie_id  uuid not null references public.ek_familie(id) on delete cascade,
  gelesen_am  timestamptz not null default now(),

  primary key (dokument_id, familie_id)
);

comment on table public.ek_dokument_gelesen is 'Lese-Quittungen je Familie, für "Gelesen von X/Y Eltern".';

alter table public.ek_dokument_gelesen enable row level security;

drop policy if exists "ek_dokument_gelesen_select" on public.ek_dokument_gelesen;
create policy "ek_dokument_gelesen_select"
  on public.ek_dokument_gelesen for select
  to authenticated
  using (true);
-- Die Zahl "gelesen von X/Y" ist für alle Eltern sichtbar (wie im Mockup);
-- einzelne Familiennamen werden auf der Oberfläche bewusst nicht angezeigt.

drop policy if exists "ek_dokument_gelesen_insert" on public.ek_dokument_gelesen;
create policy "ek_dokument_gelesen_insert"
  on public.ek_dokument_gelesen for insert
  to authenticated
  with check (
    exists (select 1 from public.ek_familie f where f.id = familie_id and f.eltern_user_id = auth.uid())
  );


-- ============================================================================
-- 8) ek_termin + RSVP (Termine.dc.html)
-- ============================================================================

create table if not exists public.ek_termin (
  id              uuid primary key default gen_random_uuid(),
  titel           text not null,
  typ             text not null,
  datum           date not null,
  uhrzeit         text,
  ort             text,
  fuer_kind_id    uuid references public.ek_kind(id) on delete cascade,
  anmeldelink     text,
  rsvp_relevant   boolean not null default false,
  erstellt_von    uuid not null references public.ek_trainer(id),
  created_at      timestamptz not null default now(),

  constraint ek_termin_titel_len check (char_length(trim(titel)) between 1 and 200),
  constraint ek_termin_typ check (typ in ('training', 'wettkampf', 'frist'))
);

comment on table public.ek_termin is 'Termine (Training/Wettkampf/Frist). fuer_kind_id null = Kader-weit, sonst für ein einzelnes Kind.';

create index if not exists ek_termin_datum_idx on public.ek_termin (datum);

alter table public.ek_termin enable row level security;

drop policy if exists "ek_termin_select" on public.ek_termin;
create policy "ek_termin_select"
  on public.ek_termin for select
  to authenticated
  using (true);
-- Kader-weite Termine für alle sichtbar; auf ein Kind bezogene Termine
-- zeigt die Oberfläche nur in dessen Trainingsplan-Kontext an — kein
-- RLS-Ausschluss nötig, da die Terminliste ohnehin kein privates Detail
-- jenseits des Kindnamens enthält (gleiche Kader-Gruppe).

drop policy if exists "ek_termin_insert" on public.ek_termin;
create policy "ek_termin_insert"
  on public.ek_termin for insert
  to authenticated
  with check (public.ek_is_regionaltrainer());

drop policy if exists "ek_termin_update" on public.ek_termin;
create policy "ek_termin_update"
  on public.ek_termin for update
  to authenticated
  using (public.ek_is_regionaltrainer())
  with check (public.ek_is_regionaltrainer());

drop policy if exists "ek_termin_delete" on public.ek_termin;
create policy "ek_termin_delete"
  on public.ek_termin for delete
  to authenticated
  using (public.ek_is_regionaltrainer());

create table if not exists public.ek_termin_rsvp (
  termin_id uuid not null references public.ek_termin(id) on delete cascade,
  kind_id   uuid not null references public.ek_kind(id) on delete cascade,
  status    text not null,
  updated_at timestamptz not null default now(),

  primary key (termin_id, kind_id),
  constraint ek_termin_rsvp_status check (status in ('zugesagt', 'abgesagt'))
);

comment on table public.ek_termin_rsvp is 'Zu-/Absage je Kind. Fehlende Zeile = noch keine Rückmeldung (Toggle-off löscht die Zeile).';

alter table public.ek_termin_rsvp enable row level security;

drop policy if exists "ek_termin_rsvp_select" on public.ek_termin_rsvp;
create policy "ek_termin_rsvp_select"
  on public.ek_termin_rsvp for select
  to authenticated
  using (
    public.ek_is_eltern_von(kind_id)
    or public.ek_is_kind_selbst(kind_id)
    or public.ek_is_trainer_von(kind_id)
  );

drop policy if exists "ek_termin_rsvp_write" on public.ek_termin_rsvp;
create policy "ek_termin_rsvp_write"
  on public.ek_termin_rsvp for all
  to authenticated
  using (public.ek_is_eltern_von(kind_id) or public.ek_is_kind_selbst(kind_id))
  with check (public.ek_is_eltern_von(kind_id) or public.ek_is_kind_selbst(kind_id));

create table if not exists public.ek_termin_trainer_rsvp (
  termin_id  uuid not null references public.ek_termin(id) on delete cascade,
  trainer_id uuid not null references public.ek_trainer(id) on delete cascade,
  status     text not null,
  updated_at timestamptz not null default now(),

  primary key (termin_id, trainer_id),
  constraint ek_termin_trainer_rsvp_status check (status in ('zugesagt', 'abgesagt'))
);

comment on table public.ek_termin_trainer_rsvp is 'Zu-/Absage von Trainer*innen zu einem Termin (z.B. Teilnahme an einer Trainingsmaßnahme als Betreuer*in). Fehlende Zeile = noch keine Rückmeldung.';

alter table public.ek_termin_trainer_rsvp enable row level security;

drop policy if exists "ek_termin_trainer_rsvp_select" on public.ek_termin_trainer_rsvp;
create policy "ek_termin_trainer_rsvp_select"
  on public.ek_termin_trainer_rsvp for select
  to authenticated
  using (true);

drop policy if exists "ek_termin_trainer_rsvp_write_self" on public.ek_termin_trainer_rsvp;
create policy "ek_termin_trainer_rsvp_write_self"
  on public.ek_termin_trainer_rsvp for all
  to authenticated
  using (exists (select 1 from public.ek_trainer t where t.id = trainer_id and t.user_id = auth.uid()))
  with check (exists (select 1 from public.ek_trainer t where t.id = trainer_id and t.user_id = auth.uid()));


-- ============================================================================
-- 9) ek_trainingsplan + ek_trainingstag (Trainingsplan.dc.html)
-- ============================================================================

create table if not exists public.ek_trainingsplan (
  id                  uuid primary key default gen_random_uuid(),
  kind_id             uuid not null references public.ek_kind(id) on delete cascade,
  name                text not null,
  phase_text          text,
  erstellt_von        uuid not null references public.ek_trainer(id),
  created_at          timestamptz not null default now(),

  constraint ek_trainingsplan_name_len check (char_length(trim(name)) between 1 and 200)
);

comment on table public.ek_trainingsplan is 'Ein aktueller Trainingsplan je Kind (Name + Phasen-Text, z.B. "Phase: Maximalkraft (Woche 3 von 6)").';

create index if not exists ek_trainingsplan_kind_idx on public.ek_trainingsplan (kind_id);

alter table public.ek_trainingsplan enable row level security;

drop policy if exists "ek_trainingsplan_select" on public.ek_trainingsplan;
create policy "ek_trainingsplan_select"
  on public.ek_trainingsplan for select
  to authenticated
  using (
    public.ek_is_eltern_von(kind_id)
    or public.ek_is_kind_selbst(kind_id)
    or public.ek_is_trainer_von(kind_id)
  );

drop policy if exists "ek_trainingsplan_write" on public.ek_trainingsplan;
create policy "ek_trainingsplan_write"
  on public.ek_trainingsplan for all
  to authenticated
  using (public.ek_is_trainer_von(kind_id))
  with check (public.ek_is_trainer_von(kind_id));

create table if not exists public.ek_trainingstag (
  id              uuid primary key default gen_random_uuid(),
  trainingsplan_id uuid not null references public.ek_trainingsplan(id) on delete cascade,
  wochentag       text not null,
  datum           date not null,
  titel           text not null,
  dauer_text      text,
  ist_ruhetag     boolean not null default false,
  fokus           text,
  hinweis         text,

  constraint ek_trainingstag_titel_len check (char_length(trim(titel)) between 1 and 200)
);

-- "create table if not exists" oben ist bei bereits vorhandener Tabelle ein
-- No-Op (auch für neu hinzugefügte Spalten in der Definition) — daher die
-- neue Spalte separat per ALTER TABLE nachziehen, damit erneutes Ausführen
-- dieses Skripts sie auch auf einer bestehenden Tabelle anlegt.
alter table public.ek_trainingstag add column if not exists ist_kadertraining boolean not null default false;

comment on column public.ek_trainingstag.ist_kadertraining is 'Nur relevant wenn ist_ruhetag = false: true = Kadertraining (gemeinsame Einheit), false = eigenständiges Training der/des Athlet*in. Unabhängig davon kann der Tag trotzdem Übungen (ek_uebung) tragen.';

comment on table public.ek_trainingstag is 'Die 7 Tageskarten eines Trainingsplans (Fokus + Trainerhinweis, aufklappbar).';

create index if not exists ek_trainingstag_plan_idx on public.ek_trainingstag (trainingsplan_id, datum);

alter table public.ek_trainingstag enable row level security;

drop policy if exists "ek_trainingstag_select" on public.ek_trainingstag;
create policy "ek_trainingstag_select"
  on public.ek_trainingstag for select
  to authenticated
  using (
    exists (
      select 1 from public.ek_trainingsplan p
      where p.id = ek_trainingstag.trainingsplan_id
        and (public.ek_is_eltern_von(p.kind_id) or public.ek_is_kind_selbst(p.kind_id) or public.ek_is_trainer_von(p.kind_id))
    )
  );

drop policy if exists "ek_trainingstag_write" on public.ek_trainingstag;
create policy "ek_trainingstag_write"
  on public.ek_trainingstag for all
  to authenticated
  using (
    exists (select 1 from public.ek_trainingsplan p where p.id = ek_trainingstag.trainingsplan_id and public.ek_is_trainer_von(p.kind_id))
  )
  with check (
    exists (select 1 from public.ek_trainingsplan p where p.id = ek_trainingstag.trainingsplan_id and public.ek_is_trainer_von(p.kind_id))
  );

create table if not exists public.ek_uebung (
  id                uuid primary key default gen_random_uuid(),
  trainingstag_id   uuid not null references public.ek_trainingstag(id) on delete cascade,
  name              text not null,
  anzahl_text       text,
  spezifikation     text,
  reihenfolge       integer not null default 0,
  created_at        timestamptz not null default now(),

  constraint ek_uebung_name_len check (char_length(trim(name)) between 1 and 200)
);

comment on table public.ek_uebung is 'Einzelne Übungen innerhalb eines Trainingstags (z.B. "Fingerboard · 3x10 Sek. Hang" + Spezifikation als Fließtext, worauf zu achten ist). Unabhängig von ist_kadertraining/ist_ruhetag auf dem Trainingstag nutzbar.';

create index if not exists ek_uebung_tag_idx on public.ek_uebung (trainingstag_id, reihenfolge);

alter table public.ek_uebung enable row level security;

drop policy if exists "ek_uebung_select" on public.ek_uebung;
create policy "ek_uebung_select"
  on public.ek_uebung for select
  to authenticated
  using (
    exists (
      select 1 from public.ek_trainingstag t
      join public.ek_trainingsplan p on p.id = t.trainingsplan_id
      where t.id = ek_uebung.trainingstag_id
        and (public.ek_is_eltern_von(p.kind_id) or public.ek_is_kind_selbst(p.kind_id) or public.ek_is_trainer_von(p.kind_id))
    )
  );

drop policy if exists "ek_uebung_write" on public.ek_uebung;
create policy "ek_uebung_write"
  on public.ek_uebung for all
  to authenticated
  using (
    exists (
      select 1 from public.ek_trainingstag t
      join public.ek_trainingsplan p on p.id = t.trainingsplan_id
      where t.id = ek_uebung.trainingstag_id and public.ek_is_trainer_von(p.kind_id)
    )
  )
  with check (
    exists (
      select 1 from public.ek_trainingstag t
      join public.ek_trainingsplan p on p.id = t.trainingsplan_id
      where t.id = ek_uebung.trainingstag_id and public.ek_is_trainer_von(p.kind_id)
    )
  );


-- ============================================================================
-- 10) ek_beitrag + Kommentare — Austausch Kind <-> Trainer*in
--     (Beitragsdashboard.dc.html), Eltern sehen nur lesend mit.
-- ============================================================================

create table if not exists public.ek_beitrag (
  id                    uuid primary key default gen_random_uuid(),
  kind_id               uuid not null references public.ek_kind(id) on delete cascade,
  autor_user_id         uuid not null references auth.users(id),
  titel                 text,
  text                  text not null,
  bezug_trainingstag_id uuid references public.ek_trainingstag(id) on delete set null,
  intensitaet_rating    int,
  angepinnt             boolean not null default false,
  created_at            timestamptz not null default now(),

  constraint ek_beitrag_text_len check (char_length(trim(text)) between 1 and 5000),
  constraint ek_beitrag_intensitaet_range check (intensitaet_rating is null or intensitaet_rating between 1 and 5)
);

comment on table public.ek_beitrag is 'Beiträge im Austausch zwischen einem Kind und seiner/seinen Trainer*in(nen). autor_user_id ist entweder ek_kind.auth_user_id oder ek_trainer.user_id — Eltern können nicht selbst posten (nur lesen).';

create index if not exists ek_beitrag_kind_idx on public.ek_beitrag (kind_id, created_at desc);

alter table public.ek_beitrag enable row level security;

drop policy if exists "ek_beitrag_select" on public.ek_beitrag;
create policy "ek_beitrag_select"
  on public.ek_beitrag for select
  to authenticated
  using (
    public.ek_is_eltern_von(kind_id)
    or public.ek_is_kind_selbst(kind_id)
    or public.ek_is_trainer_von(kind_id)
  );

drop policy if exists "ek_beitrag_insert" on public.ek_beitrag;
create policy "ek_beitrag_insert"
  on public.ek_beitrag for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and (public.ek_is_kind_selbst(kind_id) or public.ek_is_trainer_von(kind_id))
  );
-- Eltern sind absichtlich NICHT in der insert-Policy: sie dürfen den
-- Austausch nur lesen, schreiben können nur das Kind selbst und die
-- zugeordnete(n) Trainer*in(nen) bzw. die Regionaltrainer*in.

create table if not exists public.ek_beitrag_kommentar (
  id          uuid primary key default gen_random_uuid(),
  beitrag_id  uuid not null references public.ek_beitrag(id) on delete cascade,
  autor_user_id uuid not null references auth.users(id),
  text        text not null,
  created_at  timestamptz not null default now(),

  constraint ek_beitrag_kommentar_len check (char_length(trim(text)) between 1 and 2000)
);

comment on table public.ek_beitrag_kommentar is 'Antworten unter einem Beitrag, gleiche Schreibrechte wie ek_beitrag (Kind + Trainer*in, nicht Eltern).';

create index if not exists ek_beitrag_kommentar_beitrag_idx on public.ek_beitrag_kommentar (beitrag_id, created_at);

alter table public.ek_beitrag_kommentar enable row level security;

drop policy if exists "ek_beitrag_kommentar_select" on public.ek_beitrag_kommentar;
create policy "ek_beitrag_kommentar_select"
  on public.ek_beitrag_kommentar for select
  to authenticated
  using (
    exists (
      select 1 from public.ek_beitrag b
      where b.id = ek_beitrag_kommentar.beitrag_id
        and (public.ek_is_eltern_von(b.kind_id) or public.ek_is_kind_selbst(b.kind_id) or public.ek_is_trainer_von(b.kind_id))
    )
  );

drop policy if exists "ek_beitrag_kommentar_insert" on public.ek_beitrag_kommentar;
create policy "ek_beitrag_kommentar_insert"
  on public.ek_beitrag_kommentar for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and exists (
      select 1 from public.ek_beitrag b
      where b.id = ek_beitrag_kommentar.beitrag_id
        and (public.ek_is_kind_selbst(b.kind_id) or public.ek_is_trainer_von(b.kind_id))
    )
  );


-- ============================================================================
-- 11) Verknüpfung Ankündigung <-> Termin <-> Dokument
-- ============================================================================
-- Termin -> Dokument bleibt 1:1 (z.B. Ausschreibung zu einer Sichtung).
-- Ankündigung <-> Termin und Ankündigung <-> Dokument sind many-to-many: eine
-- Ankündigung kann z.B. gleichzeitig zu einem Wettkampf UND einer
-- Trainingsmaßnahme gehören und mehrere Dokumente betreffen — daher zwei
-- Verknüpfungstabellen statt der ursprünglich einzelnen Spalten (die beide
-- erst in der vorherigen Version dieses Skripts angelegt wurden und hier
-- durch die Verknüpfungstabellen ersetzt werden).

alter table public.ek_termin add column if not exists dokument_id uuid references public.ek_dokument(id) on delete set null;
comment on column public.ek_termin.dokument_id is 'Optionaler Bezug auf ein Dokument (z.B. Ausschreibung) zu diesem Termin.';

alter table public.ek_ankuendigung drop column if exists termin_id;
alter table public.ek_ankuendigung drop column if exists dokument_id;

create table if not exists public.ek_ankuendigung_termin (
  ankuendigung_id uuid not null references public.ek_ankuendigung(id) on delete cascade,
  termin_id       uuid not null references public.ek_termin(id) on delete cascade,
  primary key (ankuendigung_id, termin_id)
);

comment on table public.ek_ankuendigung_termin is 'Many-to-many: eine Ankündigung kann mehrere Termine betreffen (z.B. Wettkampf + Trainingsmaßnahme).';

alter table public.ek_ankuendigung_termin enable row level security;

drop policy if exists "ek_ankuendigung_termin_select" on public.ek_ankuendigung_termin;
create policy "ek_ankuendigung_termin_select"
  on public.ek_ankuendigung_termin for select
  to authenticated
  using (true);

drop policy if exists "ek_ankuendigung_termin_write" on public.ek_ankuendigung_termin;
create policy "ek_ankuendigung_termin_write"
  on public.ek_ankuendigung_termin for all
  to authenticated
  using (public.ek_is_regionaltrainer())
  with check (public.ek_is_regionaltrainer());

create table if not exists public.ek_ankuendigung_dokument (
  ankuendigung_id uuid not null references public.ek_ankuendigung(id) on delete cascade,
  dokument_id     uuid not null references public.ek_dokument(id) on delete cascade,
  primary key (ankuendigung_id, dokument_id)
);

comment on table public.ek_ankuendigung_dokument is 'Many-to-many: eine Ankündigung kann mehrere Dokumente betreffen.';

alter table public.ek_ankuendigung_dokument enable row level security;

drop policy if exists "ek_ankuendigung_dokument_select" on public.ek_ankuendigung_dokument;
create policy "ek_ankuendigung_dokument_select"
  on public.ek_ankuendigung_dokument for select
  to authenticated
  using (true);

drop policy if exists "ek_ankuendigung_dokument_write" on public.ek_ankuendigung_dokument;
create policy "ek_ankuendigung_dokument_write"
  on public.ek_ankuendigung_dokument for all
  to authenticated
  using (public.ek_is_regionaltrainer())
  with check (public.ek_is_regionaltrainer());


-- ============================================================================
-- 12) Trainer*innen-RSVP: Regionaltrainerin bestätigt die Teilnahme explizit
-- ============================================================================
-- Eine Zusage einer Trainerin/eines Trainers ist erstmal nur "interessiert/
-- verfügbar"; final gilt die Teilnahme erst, wenn die Regionaltrainerin sie
-- bestätigt (z.B. weil nicht für jede Trainingsmaßnahme alle gebraucht werden).

alter table public.ek_termin_trainer_rsvp add column if not exists bestaetigt boolean not null default false;
comment on column public.ek_termin_trainer_rsvp.bestaetigt is 'Erst wenn true, gilt die Zusage der Trainer*in als von der Regionaltrainerin final bestätigt.';

drop policy if exists "ek_termin_trainer_rsvp_regio_bestaetigen" on public.ek_termin_trainer_rsvp;
create policy "ek_termin_trainer_rsvp_regio_bestaetigen"
  on public.ek_termin_trainer_rsvp for update
  to authenticated
  using (public.ek_is_regionaltrainer())
  with check (public.ek_is_regionaltrainer());


-- ============================================================================
-- 13) Eltern dürfen im Austausch (ek_beitrag) jetzt auch selbst schreiben
-- ============================================================================
drop policy if exists "ek_beitrag_insert" on public.ek_beitrag;
create policy "ek_beitrag_insert"
  on public.ek_beitrag for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and (public.ek_is_kind_selbst(kind_id) or public.ek_is_trainer_von(kind_id) or public.ek_is_eltern_von(kind_id))
  );

drop policy if exists "ek_beitrag_kommentar_insert" on public.ek_beitrag_kommentar;
create policy "ek_beitrag_kommentar_insert"
  on public.ek_beitrag_kommentar for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and exists (
      select 1 from public.ek_beitrag b
      where b.id = ek_beitrag_kommentar.beitrag_id
        and (public.ek_is_kind_selbst(b.kind_id) or public.ek_is_trainer_von(b.kind_id) or public.ek_is_eltern_von(b.kind_id))
    )
  );

-- Damit Kind/Trainer*in einen Eltern-Beitrag in austausch.html korrekt mit
-- Namen anzeigen können, muss auch eine zugeordnete Trainer*in die Familie
-- des Kindes lesen dürfen (vorher nur die Eltern selbst + Regio, siehe
-- Abschnitt 2 — hier als zusätzliche, separate Policy ergänzt statt die
-- bestehende zu ändern, weil ek_kind an der Stelle von Abschnitt 2 noch
-- nicht existiert hätte).
drop policy if exists "ek_familie_select_trainer" on public.ek_familie;
create policy "ek_familie_select_trainer"
  on public.ek_familie for select
  to authenticated
  using (
    exists (select 1 from public.ek_kind k where k.familie_id = ek_familie.id and public.ek_is_trainer_von(k.id))
  );


-- ============================================================================
-- 14) Direktnachricht: Eltern können jede/n zugeordnete/n Trainer*in
--     anschreiben, nicht mehr nur die Regionaltrainerin — und die
--     angeschriebene Trainer*in (auch wenn nicht Regio) darf den Thread
--     lesen und beantworten.
-- ============================================================================
comment on table public.ek_direktnachricht is 'Direktnachrichten-Thread zwischen einer Familie und einer Trainer*in (Regionaltrainerin oder einer dem Kind zugeordneten Trainer*in).';

drop policy if exists "ek_direktnachricht_select" on public.ek_direktnachricht;
create policy "ek_direktnachricht_select"
  on public.ek_direktnachricht for select
  to authenticated
  using (
    exists (select 1 from public.ek_familie f where f.id = familie_id and f.eltern_user_id = auth.uid())
    or exists (select 1 from public.ek_trainer t where t.id = trainer_id and t.user_id = auth.uid())
    or public.ek_is_regionaltrainer()
  );

drop policy if exists "ek_direktnachricht_insert" on public.ek_direktnachricht;
create policy "ek_direktnachricht_insert"
  on public.ek_direktnachricht for insert
  to authenticated
  with check (
    autor_user_id = auth.uid()
    and (
      public.ek_is_regionaltrainer()
      or exists (select 1 from public.ek_trainer t where t.id = trainer_id and t.user_id = auth.uid())
      or (
        exists (select 1 from public.ek_familie f where f.id = familie_id and f.eltern_user_id = auth.uid())
        and exists (
          select 1 from public.ek_trainer t
          where t.id = trainer_id
            and (
              t.ist_regionaltrainer
              or exists (
                select 1 from public.ek_zuordnung z
                join public.ek_kind k on k.id = z.kind_id
                where k.familie_id = ek_direktnachricht.familie_id and z.trainer_id = t.id
              )
            )
        )
      )
    )
  );
-- Eltern dürfen an die Regionaltrainerin (immer) oder an eine Trainer*in
-- schreiben, die einem ihrer Kinder über ek_zuordnung zugeordnet ist; die
-- angeschriebene Trainer*in selbst darf immer in ihren eigenen Threads
-- schreiben (Antwort), die Regionaltrainerin in allen Threads.


-- ============================================================================
-- 15) Trainingslager/Trainingscamp (mehrtägig), Termin bearbeiten/absagen/
--     löschen, Trainer*innen-RSVP pro Tag bei mehrtägigen Terminen
-- ============================================================================

-- Neue Termin-Arten: Trainingslager (TL) und Trainingscamp (TC), zusätzlich
-- zu training/wettkampf/frist.
alter table public.ek_termin drop constraint if exists ek_termin_typ;
alter table public.ek_termin add constraint ek_termin_typ
  check (typ in ('training', 'wettkampf', 'frist', 'trainingslager', 'trainingscamp'));

-- Mehrtägige Termine: enddatum >= datum (bei eintägigen Terminen = datum).
alter table public.ek_termin add column if not exists enddatum date;
update public.ek_termin set enddatum = datum where enddatum is null;
alter table public.ek_termin alter column enddatum set not null;
alter table public.ek_termin drop constraint if exists ek_termin_enddatum_check;
alter table public.ek_termin add constraint ek_termin_enddatum_check check (enddatum >= datum);
comment on column public.ek_termin.enddatum is 'Letzter Tag des Termins (bei eintägigen Terminen identisch mit datum) — z.B. für ein 3-tägiges Trainingslager.';

-- Termin absagen/löschen: erst absagen (storniert = true), erst danach darf
-- er gelöscht werden (siehe Trigger unten).
alter table public.ek_termin add column if not exists storniert boolean not null default false;
alter table public.ek_termin add column if not exists storniert_am timestamptz;
comment on column public.ek_termin.storniert is 'true = Termin wurde von der Regionaltrainerin abgesagt (bleibt sichtbar, aber markiert). Löschen ist erst danach möglich.';

create or replace function public.ek_termin_loeschen_nur_wenn_storniert()
returns trigger
language plpgsql
as $$
begin
  if not old.storniert then
    raise exception 'Dieser Termin muss zuerst abgesagt werden, bevor er gelöscht werden kann.';
  end if;
  return old;
end;
$$;

drop trigger if exists ek_termin_vor_loeschen on public.ek_termin;
create trigger ek_termin_vor_loeschen
  before delete on public.ek_termin
  for each row execute function public.ek_termin_loeschen_nur_wenn_storniert();

-- Trainer*innen-RSVP pro Tag: bei mehrtägigen Trainingslagern/-camps kann
-- eine Trainer*in für einzelne Tage statt für den gesamten Termin zusagen.
-- tag_datum ist bei eintägigen Terminen immer gleich ek_termin.datum; bei
-- "für alle Tage zusagen" legt die Oberfläche einfach eine Zeile pro Tag an.
alter table public.ek_termin_trainer_rsvp add column if not exists tag_datum date;
update public.ek_termin_trainer_rsvp r
  set tag_datum = (select t.datum from public.ek_termin t where t.id = r.termin_id)
  where tag_datum is null;
alter table public.ek_termin_trainer_rsvp alter column tag_datum set not null;
alter table public.ek_termin_trainer_rsvp drop constraint if exists ek_termin_trainer_rsvp_pkey;
alter table public.ek_termin_trainer_rsvp add constraint ek_termin_trainer_rsvp_pkey
  primary key (termin_id, trainer_id, tag_datum);
comment on column public.ek_termin_trainer_rsvp.tag_datum is 'Der konkrete Tag, für den diese Zu-/Absage gilt (bei mehrtägigen Terminen pro Tag einzeln möglich).';


-- ============================================================================
-- 16) Reaktionen (Daumen/Herz/Frage) auf Ankündigungen — Eltern & Trainer*innen
-- ============================================================================

create table if not exists public.ek_ankuendigung_reaktion (
  id              uuid primary key default gen_random_uuid(),
  ankuendigung_id uuid not null references public.ek_ankuendigung(id) on delete cascade,
  user_id         uuid not null references auth.users(id) on delete cascade,
  reaktion        text not null check (reaktion in ('daumen', 'herz', 'frage')),
  created_at      timestamptz not null default now(),

  constraint ek_ankuendigung_reaktion_unique unique (ankuendigung_id, user_id, reaktion)
);

comment on table public.ek_ankuendigung_reaktion is 'Reaktionen (Daumen hoch/Herz/Fragezeichen) von Eltern und Trainer*innen auf eine Ankündigung — je Nutzer*in pro Reaktionsart an/aus.';

create index if not exists ek_ankuendigung_reaktion_ank_idx on public.ek_ankuendigung_reaktion (ankuendigung_id);

alter table public.ek_ankuendigung_reaktion enable row level security;

drop policy if exists "ek_ankuendigung_reaktion_select" on public.ek_ankuendigung_reaktion;
create policy "ek_ankuendigung_reaktion_select"
  on public.ek_ankuendigung_reaktion for select
  to authenticated
  using (true);

drop policy if exists "ek_ankuendigung_reaktion_insert" on public.ek_ankuendigung_reaktion;
create policy "ek_ankuendigung_reaktion_insert"
  on public.ek_ankuendigung_reaktion for insert
  to authenticated
  with check (user_id = auth.uid());

drop policy if exists "ek_ankuendigung_reaktion_delete" on public.ek_ankuendigung_reaktion;
create policy "ek_ankuendigung_reaktion_delete"
  on public.ek_ankuendigung_reaktion for delete
  to authenticated
  using (user_id = auth.uid());


-- ============================================================================
-- 17) Trainingseinheiten — vom Kind selbst abgeschlossene Trainings mit
--     Pflicht-Feedback (Trainingstagebuch.dc.html / Statistik.dc.html /
--     TrainingFertig.dc.html aus dem Mockup "Athlet*in führt Training durch").
--     Bewusst ohne update/delete-Policy: einmal gespeichert, unveränderlich
--     (kein Bearbeiten-UI im Mockup vorgesehen).
-- ============================================================================

create table if not exists public.ek_trainingseinheit (
  id                  uuid primary key default gen_random_uuid(),
  kind_id             uuid not null references public.ek_kind(id) on delete cascade,
  trainingstag_id     uuid references public.ek_trainingstag(id) on delete set null,
  datum               date not null default current_date,
  titel               text not null,
  dauer_sekunden      integer,
  intensitaet         smallint not null,
  zufriedenheit_emoji text not null,
  notiz               text,
  created_at          timestamptz not null default now(),

  constraint ek_trainingseinheit_titel_len check (char_length(trim(titel)) between 1 and 200),
  constraint ek_trainingseinheit_intensitaet_range check (intensitaet between 1 and 5),
  constraint ek_trainingseinheit_emoji_erlaubt check (zufriedenheit_emoji in ('😞', '😕', '🙂', '😄', '🤩')),
  constraint ek_trainingseinheit_dauer_positiv check (dauer_sekunden is null or dauer_sekunden >= 0)
);

comment on table public.ek_trainingseinheit is 'Trainingstagebuch: ein vom Kind selbst als abgeschlossen markiertes Training. intensitaet = 1-5 Sterne ("wie intensiv"), zufriedenheit_emoji = eines von 5 festen Emojis ("wie zufrieden"), beide Pflicht; notiz optional. Für Eltern & Trainer*in sichtbar (Statistik/Trainingstagebuch), nur vom Kind selbst anlegbar, danach unveränderlich.';

create index if not exists ek_trainingseinheit_kind_idx on public.ek_trainingseinheit (kind_id, datum desc);

alter table public.ek_trainingseinheit enable row level security;

drop policy if exists "ek_trainingseinheit_select" on public.ek_trainingseinheit;
create policy "ek_trainingseinheit_select"
  on public.ek_trainingseinheit for select
  to authenticated
  using (
    public.ek_is_eltern_von(kind_id)
    or public.ek_is_kind_selbst(kind_id)
    or public.ek_is_trainer_von(kind_id)
  );

drop policy if exists "ek_trainingseinheit_insert" on public.ek_trainingseinheit;
create policy "ek_trainingseinheit_insert"
  on public.ek_trainingseinheit for insert
  to authenticated
  with check (
    public.ek_is_kind_selbst(kind_id)
    and (
      trainingstag_id is null
      or exists (
        select 1 from public.ek_trainingstag t
        join public.ek_trainingsplan p on p.id = t.trainingsplan_id
        where t.id = ek_trainingseinheit.trainingstag_id and p.kind_id = ek_trainingseinheit.kind_id
      )
    )
  );


-- ============================================================================
-- 18) RLS-Sicherheitsreview: Zugangsfelder auf ek_kind vor direkten
--     Client-Updates schützen (username/auth_user_id/zugang_erstellt_am
--     dürfen NUR die ek-kind-account Edge Function per Service-Role setzen).
-- ============================================================================
-- Befund: Die bestehende Policy "ek_kind_update_eltern_claim" erlaubt Eltern
-- das Update ihrer eigenen (oder noch unverknüpften) ek_kind-Zeile ohne
-- Spalten-Einschränkung. Die App selbst ändert username/auth_user_id/
-- zugang_erstellt_am zwar nur über die Edge Function — RLS allein verhindert
-- aber nicht, dass ein direkter REST-Call (am UI vorbei) diese Felder auf
-- der eigenen Kind-Zeile trotzdem setzt (z.B. auth_user_id auf die eigene
-- Eltern-auth.uid(), wodurch ek_is_kind_selbst() für das eigene Kind
-- plötzlich auch für den Eltern-Account zuträfe — u.a. nutzbar, um
-- Trainingstagebuch-Einträge (ek_trainingseinheit, nur per
-- ek_is_kind_selbst() anlegbar) im Namen des Kindes zu fälschen).
-- einverstaendnis_am bleibt bewusst ausgenommen: kinder-verwalten.html
-- setzt das Feld absichtlich direkt vom Eltern-Client aus.

create or replace function public.ek_kind_schuetze_zugangsfelder()
returns trigger
language plpgsql
as $$
begin
  if auth.role() in ('anon', 'authenticated') and (
    new.username is distinct from old.username
    or new.auth_user_id is distinct from old.auth_user_id
    or new.zugang_erstellt_am is distinct from old.zugang_erstellt_am
  ) then
    raise exception 'username/auth_user_id/zugang_erstellt_am dürfen nur über die ek-kind-account Edge Function (Service-Role) geändert werden.';
  end if;
  return new;
end;
$$;

comment on function public.ek_kind_schuetze_zugangsfelder() is 'Schützt die Zugangsfelder von ek_kind vor direkten Client-Updates (anon/authenticated); Service-Role (Edge Function) und administrative Direktzugriffe (kein JWT-Kontext) bleiben unberührt.';

drop trigger if exists ek_kind_vor_update_zugangsfelder on public.ek_kind;
create trigger ek_kind_vor_update_zugangsfelder
  before update on public.ek_kind
  for each row execute function public.ek_kind_schuetze_zugangsfelder();


-- ============================================================================
-- 19) RLS-Sicherheitsreview: Eltern können sich kein unverknüpftes Kind mehr
--     per direktem Update selbst zuordnen — jede Registrierung läuft jetzt
--     immer über die Bestätigung der Regionaltrainer*in (wie es bisher schon
--     für "Kind nicht gelistet" galt), siehe sachsen-kader/registrieren.html.
-- ============================================================================
-- Befund: Die bisherige Policy erlaubte per "familie_id is null" jedem
-- authentifizierten Nutzer ein UPDATE auf ein noch unverknüpftes Kind,
-- solange familie_id danach auf die eigene Familie zeigt. Die Registrierungs-
-- seite listet aber ALLE unverknüpften Kinder mit echtem Namen in einem
-- Dropdown zur freien Auswahl — ohne jede serverseitige Prüfung, ob die
-- Person tatsächlich Erziehungsberechtigte*r dieses Kindes ist. Da der
-- Registrierungslink nicht geheim ist (gilt für den gesamten Kader), hätte
-- sich so jede*r ein beliebiges fremdes Kind zuordnen und dessen
-- Trainingsplan/Trainingstagebuch/Austausch mitlesen können. Fix: der
-- Direkt-Zuordnungspfad entfällt komplett.

drop policy if exists "ek_kind_update_eltern_claim" on public.ek_kind;
create policy "ek_kind_update_eltern_claim"
  on public.ek_kind for update
  to authenticated
  using (
    public.ek_is_eltern_von(id)
    or public.ek_is_regionaltrainer()
  )
  with check (
    public.ek_is_regionaltrainer()
    or exists (select 1 from public.ek_familie f where f.id = ek_kind.familie_id and f.eltern_user_id = auth.uid())
  );
-- Eltern können jetzt nur noch ein Kind bearbeiten, das ihnen bereits
-- zugeordnet ist (z.B. eine Namenskorrektur) — die Erstzuordnung (familie_id
-- von null auf die eigene Familie) läuft ausschliesslich noch über
-- ek_offene_registrierung_bestaetigen() (security definer, nur Regio).

alter table public.ek_offene_registrierung add column if not exists vermuteter_kind_id uuid references public.ek_kind(id) on delete set null;
comment on column public.ek_offene_registrierung.vermuteter_kind_id is 'Optionaler Vorschlag aus der Registrierungsseite (Eltern haben ein Kind aus der Liste ausgewählt) — dient der Regionaltrainer*in nur als Vorauswahl im Bestätigungs-Dropdown, ersetzt NICHT die manuelle Prüfung/Bestätigung.';


-- ============================================================================
-- 20) Meldung an die PSG-Beauftragte (Prävention sexualisierte Gewalt)
-- ============================================================================
-- Kinder können über einen eigenen Menüpunkt eine Meldung abgeben (z.B. bei
-- einem Übergriff/einer Grenzüberschreitung), wahlweise mit Namen oder
-- komplett anonym. Bewusst als eigener, von allem anderen isolierter
-- Meldeweg gebaut, NICHT wie der sonstige Austausch zwischen Kind/Eltern/
-- Trainer*in:
--   - Keine select/update/delete-Policy für irgendeine Rolle (auch nicht
--     Regionaltrainer*in!) — damit kann niemand in der App Meldungen lesen,
--     auch nicht, wenn die gemeldete Person zufällig selbst Trainer*in oder
--     Regionaltrainer*in ist. Lesbar sind Zeilen nur direkt im Supabase-
--     Dashboard (umgeht RLS) und per E-Mail an die PSG-Beauftragte (siehe
--     Edge Function notify-psg-meldung + Trigger in manual-triggers.sql).
--   - Bei anonym = true wird kind_id NICHT gesetzt (Check-Constraint
--     erzwingt das) — die Meldung ist dann auch technisch nicht auf ein
--     bestimmtes Kind zurückführbar, nicht nur "in der UI versteckt".
create table if not exists public.ek_psg_meldung (
  id              uuid primary key default gen_random_uuid(),
  anonym          boolean not null,
  kind_id         uuid references public.ek_kind(id) on delete set null,
  text            text not null,
  vorfall_datum   date,
  created_at      timestamptz not null default now(),

  constraint ek_psg_meldung_text_len check (char_length(trim(text)) between 1 and 5000),
  constraint ek_psg_meldung_anonym_konsistenz check (
    (anonym = true and kind_id is null) or (anonym = false and kind_id is not null)
  )
);

comment on table public.ek_psg_meldung is 'Meldungen von Kindern an die PSG-Beauftragte bei Grenzüberschreitungen/Übergriffen. Absichtlich für NIEMANDEN in der App einsehbar (keine select-Policy) — nur per E-Mail an die PSG-Beauftragte und für den Betreiber direkt im Supabase-Dashboard. Bei anonymer Meldung bleibt kind_id leer.';

alter table public.ek_psg_meldung enable row level security;

drop policy if exists "ek_psg_meldung_insert" on public.ek_psg_meldung;
create policy "ek_psg_meldung_insert"
  on public.ek_psg_meldung for insert
  to authenticated
  with check (
    (anonym = true and kind_id is null)
    or (anonym = false and kind_id is not null and public.ek_is_kind_selbst(kind_id))
  );


-- ============================================================================
-- 21) Lesestatus Austausch (für das Benachrichtigungs-Badge auf kind-start.html)
-- ============================================================================
-- Vorher wurde "neu" rein zeitbasiert ermittelt (alles aus den letzten 7
-- Tagen, unabhängig davon, ob das Kind es schon gelesen hatte) — dadurch
-- blieb das Badge bis zu einer Woche lang sichtbar, auch direkt nachdem das
-- Kind den Austausch bereits geöffnet hatte. Jetzt wird pro Kind gespeichert,
-- wann es den Austausch zuletzt geöffnet hat; alles danach Erstellte zählt
-- als neu. austausch.html trägt bei jedem Öffnen (Kind-Ansicht) den
-- aktuellen Zeitpunkt ein.
create table if not exists public.ek_austausch_gesehen (
  kind_id         uuid primary key references public.ek_kind(id) on delete cascade,
  zuletzt_gesehen timestamptz not null default now()
);

comment on table public.ek_austausch_gesehen is 'Je Kind der Zeitpunkt, zu dem es den Austausch zuletzt geöffnet hat — Grundlage für das "X neue Antworten"-Badge auf kind-start.html.';

alter table public.ek_austausch_gesehen enable row level security;

drop policy if exists "ek_austausch_gesehen_select" on public.ek_austausch_gesehen;
create policy "ek_austausch_gesehen_select"
  on public.ek_austausch_gesehen for select
  to authenticated
  using (public.ek_is_kind_selbst(kind_id));

drop policy if exists "ek_austausch_gesehen_insert" on public.ek_austausch_gesehen;
create policy "ek_austausch_gesehen_insert"
  on public.ek_austausch_gesehen for insert
  to authenticated
  with check (public.ek_is_kind_selbst(kind_id));

drop policy if exists "ek_austausch_gesehen_update" on public.ek_austausch_gesehen;
create policy "ek_austausch_gesehen_update"
  on public.ek_austausch_gesehen for update
  to authenticated
  using (public.ek_is_kind_selbst(kind_id))
  with check (public.ek_is_kind_selbst(kind_id));


-- ============================================================================
-- 22) Zielgruppe für Ankündigungen + Umfragen (Ankündigung mit Abstimmung)
-- ============================================================================
-- Eine Ankündigung kann sich jetzt an alle, nur Eltern, nur Trainer*innen
-- oder nur Kinder richten (zielgruppe) statt immer an alle. Zusätzlich kann
-- eine Ankündigung eine Umfrage sein: dann hat sie Antwortoptionen
-- (ek_umfrage_option) und Stimmen (ek_umfrage_stimme) statt nur Kommentare.
-- Die Umfrage selbst zählt weiterhin als Ankündigung (kommunikation.html und
-- das Dashboard zeigen sie dort), nur mit zusätzlicher Abstimmungs-UI.

alter table public.ek_ankuendigung add column if not exists zielgruppe text not null default 'alle';
alter table public.ek_ankuendigung drop constraint if exists ek_ankuendigung_zielgruppe_check;
alter table public.ek_ankuendigung add constraint ek_ankuendigung_zielgruppe_check check (zielgruppe in ('alle', 'eltern', 'trainer', 'kind'));
alter table public.ek_ankuendigung add column if not exists ist_umfrage boolean not null default false;

comment on column public.ek_ankuendigung.zielgruppe is 'An wen sich die Ankündigung richtet: alle, nur Eltern, nur Trainer*innen oder nur Kinder.';
comment on column public.ek_ankuendigung.ist_umfrage is 'true = diese Ankündigung ist eine Umfrage mit Antwortoptionen (siehe ek_umfrage_option/ek_umfrage_stimme).';

-- Sichtbarkeit jetzt zielgruppen-abhängig statt pauschal "true".
drop policy if exists "ek_ankuendigung_select" on public.ek_ankuendigung;
create policy "ek_ankuendigung_select"
  on public.ek_ankuendigung for select
  to authenticated
  using (
    zielgruppe = 'alle'
    or (zielgruppe = 'eltern' and exists (select 1 from public.ek_familie f where f.eltern_user_id = auth.uid()))
    or (zielgruppe = 'trainer' and exists (select 1 from public.ek_trainer t where t.user_id = auth.uid()))
    or (zielgruppe = 'kind' and exists (select 1 from public.ek_kind k where k.auth_user_id = auth.uid()))
  );

create table if not exists public.ek_umfrage_option (
  id              uuid primary key default gen_random_uuid(),
  ankuendigung_id uuid not null references public.ek_ankuendigung(id) on delete cascade,
  text            text not null,
  reihenfolge     int not null default 0,

  constraint ek_umfrage_option_len check (char_length(trim(text)) between 1 and 200)
);

comment on table public.ek_umfrage_option is 'Antwortoptionen einer Umfrage-Ankündigung.';

create index if not exists ek_umfrage_option_ank_idx on public.ek_umfrage_option (ankuendigung_id);

alter table public.ek_umfrage_option enable row level security;

drop policy if exists "ek_umfrage_option_select" on public.ek_umfrage_option;
create policy "ek_umfrage_option_select"
  on public.ek_umfrage_option for select
  to authenticated
  using (exists (select 1 from public.ek_ankuendigung a where a.id = ankuendigung_id));
-- Die exists-Prüfung läuft selbst unter RLS: wessen Zielgruppe nicht passt,
-- sieht die Ankündigung in ek_ankuendigung_select schon nicht — und damit
-- hier auch keine Optionen dazu.

drop policy if exists "ek_umfrage_option_insert" on public.ek_umfrage_option;
create policy "ek_umfrage_option_insert"
  on public.ek_umfrage_option for insert
  to authenticated
  with check (public.ek_is_regionaltrainer());

create table if not exists public.ek_umfrage_stimme (
  id              uuid primary key default gen_random_uuid(),
  ankuendigung_id uuid not null references public.ek_ankuendigung(id) on delete cascade,
  option_id       uuid not null references public.ek_umfrage_option(id) on delete cascade,
  user_id         uuid not null references auth.users(id) on delete cascade,
  created_at      timestamptz not null default now(),

  constraint ek_umfrage_stimme_unique unique (ankuendigung_id, user_id)
);

comment on table public.ek_umfrage_stimme is 'Eine Stimme pro Nutzer*in (Eltern/Trainer*in/Kind) und Umfrage — erneutes Abstimmen ersetzt die vorherige Stimme.';

create index if not exists ek_umfrage_stimme_ank_idx on public.ek_umfrage_stimme (ankuendigung_id);
create index if not exists ek_umfrage_stimme_option_idx on public.ek_umfrage_stimme (option_id);

alter table public.ek_umfrage_stimme enable row level security;

drop policy if exists "ek_umfrage_stimme_select" on public.ek_umfrage_stimme;
create policy "ek_umfrage_stimme_select"
  on public.ek_umfrage_stimme for select
  to authenticated
  using (exists (select 1 from public.ek_ankuendigung a where a.id = ankuendigung_id));
-- Stimmenzahl je Option ist für alle sichtbar, die die Umfrage selbst sehen
-- dürfen — wie bei einer echten Abstimmung üblich.

drop policy if exists "ek_umfrage_stimme_insert" on public.ek_umfrage_stimme;
create policy "ek_umfrage_stimme_insert"
  on public.ek_umfrage_stimme for insert
  to authenticated
  with check (user_id = auth.uid());

drop policy if exists "ek_umfrage_stimme_update" on public.ek_umfrage_stimme;
create policy "ek_umfrage_stimme_update"
  on public.ek_umfrage_stimme for update
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "ek_umfrage_stimme_delete" on public.ek_umfrage_stimme;
create policy "ek_umfrage_stimme_delete"
  on public.ek_umfrage_stimme for delete
  to authenticated
  using (user_id = auth.uid());


-- ============================================================================
-- Nach dem Ausführen prüfen (im Dashboard):
-- Table Editor -> alle ek_*-Tabellen vorhanden, leer, RLS enabled.
-- Storage -> Bucket "ek-dokumente" einmalig manuell anlegen (privat).
-- Die RLS-Policies für den Bucket legt dieses Skript selbst an (Abschnitt
-- "ek_dokument"), der Bucket selbst muss aber im Dashboard erstellt werden.
-- Erste Regionaltrainer*in: zuerst ganz normal über sachsen-kader/login.html
-- als Trainer*in registrieren, dann im SQL Editor das Update aus Abschnitt 1
-- ausführen (ist_regionaltrainer = true).
--
-- Prüfen, ob dieser komplette Stand bereits ausgeführt wurde (falls ein
-- Fehler/Verhalten auftritt, das nach einer veralteten Kopie aussieht):
--   select table_name from information_schema.tables where table_name = 'ek_umfrage_option';
-- Kommt eine Zeile zurück, ist der Stand ab Abschnitt 22 (Zielgruppe +
-- Umfragen) aktiv. Kommt nichts zurück, bitte die GESAMTE Datei
-- (nicht nur einen Ausschnitt) neu aus GitHub kopieren und im SQL Editor
-- ausführen — der Editor cacht sonst leicht eine ältere Version in einem
-- offenen Tab.
--
-- Für Abschnitt 20 zusätzlich nötig (einmalig, nicht Teil dieser SQL-Datei):
--   1. Edge Function supabase/functions/notify-psg-meldung deployen
--      (supabase functions deploy notify-psg-meldung).
--   2. Secret setzen, sobald die echte Adresse feststeht:
--      supabase secrets set PSG_BEAUFTRAGTE_EMAIL=<echte-adresse>
--      (Bis dahin werden Meldungen weiterhin gespeichert, nur der
--      E-Mail-Versand bleibt aus — siehe Logs der Function.)
--   3. Trigger aus supabase/manual-triggers.sql (Abschnitt "ek_psg_meldung
--      -> notify-psg-meldung") einmalig im SQL Editor ausführen, damit ein
--      INSERT die Function tatsächlich aufruft.
-- ============================================================================
