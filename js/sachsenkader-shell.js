// BETAMOVE — Eltern-Plattform Sachsen-Grundlagenkader: gemeinsame Shell
// ============================================================================
// Topbar + Sidebar-Navigation + mobile Tab-Leiste sehen auf allen
// Eltern-Seiten (uebersicht/kommunikation/dokumente/termine/trainingsplan/
// austausch/kinder-verwalten) exakt gleich aus — hier einmal gebaut statt in
// jeder .html-Datei wiederholt, nach demselben "ein Helfer, viele
// Standalone-Seiten"-Prinzip wie js/main.js/js/account.js. Jede Seite bindet
// dieses Skript zusätzlich zu js/sachsenkader-client.js ein und ruft
// window.ekShell.requireEltern()/renderElternShell(...) auf.
(function () {
  const NAV_ITEMS = [
    { key: 'uebersicht', href: 'uebersicht.html', label: 'Übersicht', bg: '#DEE4EC', fg: '#114A7A',
      icon: '<path d="M3 11.5 12 4l9 7.5"/><path d="M5 10v10h14V10"/>' },
    { key: 'kommunikation', href: 'kommunikation.html', label: 'Kommunikation', bg: '#E6E1F2', fg: '#5B4B8A',
      icon: '<path d="M4 5h16v12H9l-4 4z"/>' },
    { key: 'dokumente', href: 'dokumente.html', label: 'Dokumente', bg: '#F3E8CF', fg: '#9C6B1F',
      icon: '<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5"/><path d="M9 13h6M9 17h6"/>' },
    { key: 'termine', href: 'termine.html', label: 'Termine', bg: '#F0DDD6', fg: '#A85D49',
      icon: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 9h18M8 3v4M16 3v4"/>' },
    { key: 'trainingsplan', href: 'trainingsplan.html', label: 'Trainingsplan', bg: '#DCEEE5', fg: '#2F6A54',
      icon: '<rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 3h6v3H9z"/><path d="M9 11h6M9 15h6"/>' },
    { key: 'tagebuch', href: 'tagebuch.html', label: 'Trainingstagebuch', bg: '#DCEEF0', fg: '#1F6E7A',
      icon: '<path d="M12 7c-2-1.3-4.5-1.7-7-1.3v12.6c2.5-.4 5 0 7 1.3 2-1.3 4.5-1.7 7-1.3V5.7c-2.5-.4-5 0-7 1.3z"/><path d="M12 7v12.6"/>' },
    { key: 'austausch', href: 'austausch.html', label: 'Austausch mit Trainer*in', bg: '#DCEEF0', fg: '#1F6E7A',
      icon: '<circle cx="9" cy="8" r="3.2"/><path d="M3.5 19c0-3 2.5-5 5.5-5s5.5 2 5.5 5"/><circle cx="17" cy="9" r="2.6"/><path d="M15.5 19c.1-2.2 1.6-3.8 3.6-4.1"/>' },
    { key: 'kinder-verwalten', href: 'kinder-verwalten.html', label: 'Athlet*innen verwalten', bg: '#F3DEE7', fg: '#8C4060',
      icon: '<circle cx="12" cy="8" r="4"/><path d="M4 20c0-4.4 3.6-7 8-7s8 2.6 8 7"/>' },
  ];

  function svgIcon(inner, size) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" style="width:' + size + 'px;height:' + size + 'px">' + inner + '</svg>';
  }

  // Dieselbe farbige Seitenleiste wie bei den Eltern-Seiten (oben), aber für
  // die Trainer*innen-Seiten (regionaltrainer/athleten-uebersicht/
  // dokumente/termine/trainer-termine/kommunikation) — dieselbe volle Liste
  // auf jeder dieser Seiten, damit man von überall aus überallhin kommt.
  // "Trainingsplan bearbeiten" ist bewusst KEIN eigener Menüpunkt mehr: wie
  // Statistik und Austausch ist es nur noch über die Kachel einer Athletin
  // auf athleten-uebersicht.html -> athlet-unterseite.html erreichbar.
  const TRAINER_NAV_ITEMS = [
    { key: 'dashboard', href: 'regionaltrainer.html', label: 'Übersicht', bg: '#DEE4EC', fg: '#114A7A',
      icon: '<path d="M3 11.5 12 4l9 7.5"/><path d="M5 10v10h14V10"/>' },
    { key: 'athleten', href: 'athleten-uebersicht.html', label: 'Kader-Athletinnen', bg: '#DCEEE5', fg: '#2F6A54',
      icon: '<circle cx="12" cy="8" r="4"/><path d="M4 20c0-4.4 3.6-7 8-7s8 2.6 8 7"/>' },
    { key: 'dokumente', href: 'dokumente.html', label: 'Dokumente', bg: '#F3E8CF', fg: '#9C6B1F',
      icon: '<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5"/><path d="M9 13h6M9 17h6"/>' },
    { key: 'termine', href: 'termine.html', label: 'Termine', bg: '#F0DDD6', fg: '#A85D49',
      icon: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 9h18M8 3v4M16 3v4"/>' },
    { key: 'trainer-termine', href: 'trainer-termine.html', label: 'Meine Zu-/Absagen', bg: '#F0DDD6', fg: '#A85D49',
      icon: '<path d="M8 12l3 3 5-6"/><circle cx="12" cy="12" r="9"/>' },
    { key: 'kommunikation', href: 'kommunikation.html', label: 'Kommunikation', bg: '#E6E1F2', fg: '#5B4B8A',
      icon: '<path d="M4 5h16v12H9l-4 4z"/>' },
  ];

  function trainerNavHtml(activeKey) {
    return TRAINER_NAV_ITEMS.map((item) => {
      const active = item.key === activeKey;
      const style = active ? 'background:' + item.bg + ';color:' + item.fg + ';font-weight:600' : 'color:#114A7A';
      return '<a href="' + item.href + '" class="navlink2' + (active ? ' active' : '') + '" style="' + style + '">' +
        '<span class="navicon" style="background:' + (active ? item.fg : item.bg) + ';color:' + (active ? '#ffffff' : item.fg) + '">' + svgIcon(item.icon, 16) + '</span>' +
        item.label +
      '</a>';
    }).join('');
  }

  // Icon-only Variante von trainerNavHtml für die mobile Tab-Leiste
  // (#ekBottomTabs) der vier Trainer-Standalone-Seiten — dieselbe Liste,
  // dasselbe Muster wie die Eltern-Seiten weiter oben.
  function trainerBottomTabsHtml(activeKey) {
    return TRAINER_NAV_ITEMS.map((item) => {
      const active = item.key === activeKey;
      return '<a href="' + item.href + '"><span class="navicon" style="background:' + (active ? item.fg : item.bg) + ';color:' + (active ? '#ffffff' : item.fg) + '">' + svgIcon(item.icon, 18) + '</span></a>';
    }).join('');
  }

  function initialenAus(name) {
    return (name || '').trim().split(/\s+/).map((w) => w[0] || '').join('').slice(0, 2).toUpperCase() || '?';
  }

  async function logoutUndWeiter(client, loginHref) {
    try { await client.auth.signOut(); } catch (e) {}
    location.href = loginHref;
  }

  // Prüft Login, holt Session + die eigene ek_familie-Zeile. Ohne Session
  // oder ohne ek_familie-Zeile -> Redirect zu login.html.
  async function requireEltern(loginHref) {
    const { client, error } = window.ekGetClient('eltern');
    if (!client) { location.href = loginHref; return null; }
    const { data: { session } } = await client.auth.getSession();
    if (!session) { location.href = loginHref; return null; }

    const { data: familie, error: famErr } = await client
      .from('ek_familie').select('id, name, eltern_user_id').eq('eltern_user_id', session.user.id).maybeSingle();
    if (famErr || !familie) { location.href = loginHref; return null; }

    return { client, session, familie };
  }

  // Lädt die Kinder einer Familie inkl. zugeordneter Trainer*innen-Namen
  // (für "Trainer*in: X · Ko-Trainer*in: Y") — von fast jeder Eltern-Seite
  // gebraucht (Sidebar-Kinder-Label, Übersicht, Trainingsplan-Tabs, ...).
  async function ladeKinderMitTrainern(client, familieId) {
    const { data: kinder } = await client
      .from('ek_kind').select('id, vorname, nachname, username, auth_user_id, zugang_erstellt_am').eq('familie_id', familieId).order('created_at');
    if (!kinder || !kinder.length) return [];

    const kindIds = kinder.map((k) => k.id);
    const { data: zuordnungen } = await client
      .from('ek_zuordnung').select('kind_id, ek_trainer(vorname, nachname)').in('kind_id', kindIds);

    return kinder.map((k) => {
      const trainerNamen = (zuordnungen || [])
        .filter((z) => z.kind_id === k.id)
        .map((z) => z.ek_trainer ? (z.ek_trainer.vorname + ' ' + z.ek_trainer.nachname) : null)
        .filter(Boolean);
      let trainerLabel = 'Noch keine Trainer*in zugeordnet';
      if (trainerNamen.length === 1) trainerLabel = 'Trainer*in: ' + trainerNamen[0];
      else if (trainerNamen.length > 1) trainerLabel = 'Trainer*in: ' + trainerNamen[0] + ' · Ko-Trainer*in: ' + trainerNamen.slice(1).join(', ');
      return { ...k, trainerNamen, trainerLabel };
    });
  }

  function renderElternShell(opts) {
    const { activeKey, familie, kinder, client, loginHref } = opts;
    const topbar = document.getElementById('ekTopbar');
    if (topbar) {
      topbar.innerHTML =
        '<div style="display:flex;align-items:center;gap:12px">' +
          '<span style="font-size:20px;font-weight:700;color:#114A7A">BETAMOVE</span>' +
          '<span class="pill">Eltern-Portal</span>' +
        '</div>' +
        '<div style="position:relative">' +
          '<button id="ekProfilBtn" style="width:36px;height:36px;border-radius:999px;background:#DEE4EC;border:none;cursor:pointer;display:flex;align-items:center;justify-content:center;font-size:14px;font-weight:600;color:#114A7A;font-family:inherit">' + initialenAus(familie.name) + '</button>' +
          '<div id="ekProfilMenu" class="card" hidden style="position:absolute;top:44px;right:0;padding:14px 16px;min-width:160px;z-index:30;display:flex;flex-direction:column;gap:8px">' +
            '<span style="font-size:14px;font-weight:600;white-space:nowrap">' + familie.name + '</span>' +
            '<a href="#" id="ekAbmelden" style="font-size:13px">Abmelden</a>' +
          '</div>' +
        '</div>';
      const profilBtn = document.getElementById('ekProfilBtn');
      const profilMenu = document.getElementById('ekProfilMenu');
      if (profilBtn && profilMenu) {
        profilBtn.addEventListener('click', (e) => { e.stopPropagation(); profilMenu.hidden = !profilMenu.hidden; });
        document.addEventListener('click', () => { profilMenu.hidden = true; });
      }
      const abmeldenLink = document.getElementById('ekAbmelden');
      if (abmeldenLink) abmeldenLink.addEventListener('click', (e) => { e.preventDefault(); logoutUndWeiter(client, loginHref); });
    }

    const sidebar = document.getElementById('ekSidebar');
    if (sidebar) {
      const navHtml = NAV_ITEMS.map((item) => {
        const active = item.key === activeKey;
        const style = active ? 'background:' + item.bg + ';color:' + item.fg + ';font-weight:600' : 'color:#114A7A';
        return '<a href="' + item.href + '" class="navlink' + (active ? ' active' : '') + '" style="' + style + '">' +
          '<span class="navicon" style="background:' + (active ? item.fg : item.bg) + ';color:' + (active ? '#ffffff' : item.fg) + '">' + svgIcon(item.icon, 17) + '</span>' +
          item.label +
        '</a>';
      }).join('');

      sidebar.innerHTML = '<nav style="display:flex;flex-direction:column;gap:4px">' + navHtml + '</nav>';
    }

    const bottomTabs = document.getElementById('ekBottomTabs');
    if (bottomTabs) {
      bottomTabs.innerHTML = NAV_ITEMS.map((item) => {
        const active = item.key === activeKey;
        return '<a href="' + item.href + '"><span class="navicon" style="background:' + (active ? item.fg : item.bg) + ';color:' + (active ? '#ffffff' : item.fg) + '">' + svgIcon(item.icon, 18) + '</span></a>';
      }).join('');
    }
  }

  // Vier feste Reiter für die Athlet*innen-Seiten (kind-start/trainingsplan/
  // tagebuch/statistik) — exakt dieselben Farben wie im genehmigten Mockup
  // "Athlet*in führt Training durch" (Main.dc.html Menüleiste). Austausch hat
  // bewusst keinen eigenen Reiter (genau wie im Mockup), bleibt aber über die
  // Karte auf kind-start.html erreichbar.
  const KIND_NAV_ITEMS = [
    { key: 'start', href: 'kind-start.html', label: 'Start', bg: '#DEE4EC', fg: '#114A7A',
      icon: '<path d="M3 11.5 12 4l9 7.5"/><path d="M5 10v10h14V10"/>' },
    { key: 'trainingsplan', href: 'trainingsplan.html', label: 'Trainingsplan', bg: '#DCEEE5', fg: '#2F6A54',
      icon: '<rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 3h6v3H9z"/><path d="M9 11h6M9 15h6"/>' },
    { key: 'tagebuch', href: 'tagebuch.html', label: 'Tagebuch', bg: '#DCEEF0', fg: '#1F6E7A',
      icon: '<path d="M12 7c-2-1.3-4.5-1.7-7-1.3v12.6c2.5-.4 5 0 7 1.3 2-1.3 4.5-1.7 7-1.3V5.7c-2.5-.4-5 0-7 1.3z"/><path d="M12 7v12.6"/>' },
    { key: 'statistik', href: 'statistik.html', label: 'Statistik', bg: '#E6E1F2', fg: '#8456CE',
      icon: '<path d="M4 20V10M12 20V4M20 20v-7"/>' },
  ];

  async function requireKind(loginHref) {
    const { client, error } = window.ekGetClient('kind');
    if (!client) { location.href = loginHref; return null; }
    const { data: { session } } = await client.auth.getSession();
    if (!session) { location.href = loginHref; return null; }

    const { data: kind, error: kindErr } = await client
      .from('ek_kind').select('id, vorname, nachname, username').eq('auth_user_id', session.user.id).maybeSingle();
    if (kindErr || !kind) { location.href = loginHref; return null; }

    return { client, session, kind };
  }

  // Schwimmende Pille wie die echte .ek-bottom-tabs-Leiste der Eltern-/
  // Trainer*innen-Seiten, aber bewusst eine eigene Klasse (.ek-kind-tabs,
  // siehe css/sachsenkader.css) statt .ek-bottom-tabs: die Kind-Seiten sind
  // IMMER im schmalen Phone-Layout (.ek-kind-app), unabhängig von der echten
  // Fensterbreite, während .ek-bottom-tabs nur unterhalb von 760px einblendet
  // (dort wechselt die breite Eltern-Sidebar auf Tabs).
  function renderKindTabBar(activeKey) {
    const el = document.getElementById('ekKindTabs');
    if (!el) return;
    el.className = 'ek-kind-tabs';
    el.innerHTML = KIND_NAV_ITEMS.map((item) => {
      const active = item.key === activeKey;
      return '<a href="' + item.href + '"><span class="navicon" style="background:' + (active ? item.fg : item.bg) + ';color:' + (active ? '#ffffff' : item.fg) + '">' + svgIcon(item.icon, 18) + '</span></a>';
    }).join('');
  }

  // Streak (Tage in Folge mit mind. einer abgeschlossenen Einheit), bester
  // Streak je, Gesamtzahl + daraus abgeleitetes Level (alle 5 Einheiten ein
  // Level, gedeckelt bei 20 — "von 20 Leveln insgesamt" aus dem Mockup) für
  // kind-start.html + statistik.html. Läuft rein über ek_trainingseinheit.datum,
  // bewusst ohne eigene Streak/Level-Spalten (würde sonst aus dem Ruder laufen
  // sobald jemand im Nachhinein eine Einheit anlegt).
  async function ladeStreakUndLevel(client, kindId) {
    const { data } = await client.from('ek_trainingseinheit').select('datum').eq('kind_id', kindId).order('datum', { ascending: false });
    const tage = [...new Set((data || []).map((e) => e.datum))].sort().reverse();
    const tageSet = new Set(tage);
    const heute = window.ekHeute();
    const gestern = window.ekDatumStr(new Date(Date.now() - 86400000));

    function tagDavor(d) { return window.ekDatumStr(new Date(new Date(d + 'T00:00:00').getTime() - 86400000)); }

    let streakAktuell = 0;
    let cursor = tageSet.has(heute) ? heute : (tageSet.has(gestern) ? gestern : null);
    while (cursor && tageSet.has(cursor)) { streakAktuell++; cursor = tagDavor(cursor); }

    let streakBest = 0;
    let lauf = 0;
    let vorher = null;
    tage.slice().sort().forEach((d) => {
      lauf = (vorher && tagDavor(d) === vorher) ? lauf + 1 : 1;
      streakBest = Math.max(streakBest, lauf);
      vorher = d;
    });
    streakBest = Math.max(streakBest, streakAktuell);

    const gesamt = (data || []).length;
    const EINHEITEN_PRO_LEVEL = 5;
    const MAX_LEVEL = 20;
    const level = Math.min(MAX_LEVEL, Math.floor(gesamt / EINHEITEN_PRO_LEVEL) + 1);
    const imLevel = gesamt % EINHEITEN_PRO_LEVEL;
    const amMaxLevel = level >= MAX_LEVEL;

    return {
      streakAktuell,
      streakBest,
      gesamt,
      level,
      maxLevel: MAX_LEVEL,
      amMaxLevel,
      fortschrittProzent: amMaxLevel ? 100 : Math.round((imLevel / EINHEITEN_PRO_LEVEL) * 100),
      restEinheiten: amMaxLevel ? 0 : (EINHEITEN_PRO_LEVEL - imLevel),
    };
  }

  // Trainer*innen-Liste eines einzelnen Kindes (für Autor-Zuordnung im
  // Austausch und für Zuordnungs-Anzeigen) — unabhängig davon, ob eltern-,
  // kind- oder trainer-Client aufruft (ek_zuordnung_select erlaubt alle drei).
  async function ladeTrainerFuerKind(client, kindId) {
    const { data } = await client
      .from('ek_zuordnung').select('ek_trainer(id, user_id, vorname, nachname)').eq('kind_id', kindId);
    return (data || []).map((z) => z.ek_trainer).filter(Boolean);
  }

  // Löst eine einzelne Athletin/einen Athleten für die Trainer*innen-
  // Unterseiten (athlet-unterseite/athlet-statistik/
  // athlet-trainingsplan-uebersicht) aus dem ?kind=-Parameter auf. Die
  // Regionaltrainerin sieht jede*n; eine zugeordnete Trainer*in nur über
  // ek_zuordnung — ein fremdes Kind liefert dadurch automatisch null
  // (RLS-sicher, kein eigener Berechtigungs-Check nötig). Gibt null zurück,
  // wenn die id fehlt, nicht existiert oder nicht zugeordnet ist.
  async function ladeAthletFuerTrainer(client, trainer, kindId) {
    if (!kindId) return null;
    if (trainer.ist_regionaltrainer) {
      const { data } = await client.from('ek_kind').select('id, vorname, nachname').eq('id', kindId).maybeSingle();
      return data || null;
    }
    const { data } = await client
      .from('ek_zuordnung').select('ek_kind(id, vorname, nachname)').eq('trainer_id', trainer.id).eq('kind_id', kindId).maybeSingle();
    return (data && data.ek_kind) || null;
  }

  // Gemeinsamer "← Zurück zu {Name}"-Link für die drei chromelosen
  // Athlet*innen-Unterseiten (kein Sidebar/Nav dort, analog zum genehmigten
  // Mockup AthletUnterseite/AthletStatistik/TrainerTrainingsplanUebersicht).
  function zurueckZuAthletHtml(athlet) {
    return '<a href="athlet-unterseite.html?kind=' + athlet.id + '" style="display:inline-flex;align-items:center;gap:6px;font-size:13px;font-weight:600;margin-bottom:8px">' +
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style="width:14px;height:14px"><path d="M15 18l-6-6 6-6"/></svg>' +
      'Zurück zu ' + athlet.vorname + ' ' + athlet.nachname +
    '</a>';
  }

  // Minimale Topbar für Trainer*innen-Seiten (noch keine eigene Sidebar/Nav
  // wie bei den Eltern-Seiten, da regionaltrainer.html/
  // trainingsplan-bearbeiten.html erst noch gebaut werden — hier schon mal
  // zentral, damit beide Seiten dieselbe Topbar bekommen).
  function renderTrainerTopbar(trainer, client, loginHref) {
    const topbar = document.getElementById('ekTopbar');
    if (!topbar) return;
    const name = trainer.vorname + ' ' + trainer.nachname;
    topbar.innerHTML =
      '<div style="display:flex;align-items:center;gap:12px">' +
        '<span style="font-size:20px;font-weight:700;color:#114A7A">BETAMOVE</span>' +
        '<span class="pill">' + (trainer.ist_regionaltrainer ? 'Regionaltrainer*in' : 'Trainer*innen-Portal') + '</span>' +
      '</div>' +
      '<div style="display:flex;align-items:center;gap:10px">' +
        '<div style="width:36px;height:36px;border-radius:999px;background:#1F6E7A;color:#ffffff;display:flex;align-items:center;justify-content:center;font-size:14px;font-weight:600">' + initialenAus(name) + '</div>' +
        '<div style="line-height:1.2">' +
          '<div style="font-size:14px;font-weight:600">' + name + '</div>' +
          '<a href="#" id="ekAbmelden" style="font-size:12px">Abmelden</a>' +
        '</div>' +
      '</div>';
    const abmeldenLink = document.getElementById('ekAbmelden');
    if (abmeldenLink) abmeldenLink.addEventListener('click', (e) => { e.preventDefault(); logoutUndWeiter(client, loginHref); });
  }

  async function requireTrainer(loginHref) {
    const { client, error } = window.ekGetClient('trainer');
    if (!client) { location.href = loginHref; return null; }
    const { data: { session } } = await client.auth.getSession();
    if (!session) { location.href = loginHref; return null; }

    const { data: trainer, error: trainerErr } = await client
      .from('ek_trainer').select('id, vorname, nachname, ist_regionaltrainer').eq('user_id', session.user.id).maybeSingle();
    if (trainerErr || !trainer) { location.href = loginHref; return null; }

    return { client, session, trainer };
  }

  // Für Seiten, die sowohl Eltern als auch Trainer*innen offenstehen
  // (Dokumente/Termine/Kommunikation): prüft erst die Eltern-, dann die
  // Trainer-Session (beide sind unabhängige Supabase-Clients mit eigenem
  // storageKey) und liefert die jeweils passende Rolle zurück.
  async function requireElternOderTrainer(loginHref) {
    const { client: elternClient } = window.ekGetClient('eltern');
    if (elternClient) {
      const { data: { session } } = await elternClient.auth.getSession();
      if (session) {
        const { data: familie } = await elternClient
          .from('ek_familie').select('id, name, eltern_user_id').eq('eltern_user_id', session.user.id).maybeSingle();
        if (familie) return { role: 'eltern', client: elternClient, session, familie };
      }
    }
    const { client: trainerClient } = window.ekGetClient('trainer');
    if (trainerClient) {
      const { data: { session } } = await trainerClient.auth.getSession();
      if (session) {
        const { data: trainer } = await trainerClient
          .from('ek_trainer').select('id, vorname, nachname, ist_regionaltrainer').eq('user_id', session.user.id).maybeSingle();
        if (trainer) return { role: 'trainer', client: trainerClient, session, trainer };
      }
    }
    location.href = loginHref;
    return null;
  }

  const TRAINER_SHARED_KEYS = ['dokumente', 'termine', 'kommunikation'];

  // Topbar + Sidebar für Trainer*innen, die eine der drei gemeinsamen
  // Eltern-Seiten (Dokumente/Termine/Kommunikation) ansehen — gleiche
  // Trainer-Topbar wie auf regionaltrainer.html, aber mit einer schlanken
  // Sidebar statt der Eltern-Kinderübersicht.
  function renderTrainerSharedShell(opts) {
    const { activeKey, trainer, client, loginHref } = opts;
    renderTrainerTopbar(trainer, client, loginHref);

    const navItems = NAV_ITEMS.filter((item) => TRAINER_SHARED_KEYS.includes(item.key));

    const sidebar = document.getElementById('ekSidebar');
    if (sidebar) {
      const navHtml = navItems.map((item) => {
        const active = item.key === activeKey;
        const style = active ? 'background:' + item.bg + ';color:' + item.fg + ';font-weight:600' : 'color:#114A7A';
        return '<a href="' + item.href + '" class="navlink' + (active ? ' active' : '') + '" style="' + style + '">' +
          '<span class="navicon" style="background:' + (active ? item.fg : item.bg) + ';color:' + (active ? '#ffffff' : item.fg) + '">' + svgIcon(item.icon, 17) + '</span>' +
          item.label +
        '</a>';
      }).join('');

      const dashboardLinkHtml =
        '<a href="regionaltrainer.html" class="navlink" style="color:#114A7A">' +
          '<span class="navicon" style="background:#DEE4EC;color:#114A7A">' + svgIcon('<path d="M15 18l-6-6 6-6"/>', 17) + '</span>Zum Dashboard' +
        '</a>';
      sidebar.innerHTML = '<nav style="display:flex;flex-direction:column;gap:4px">' + dashboardLinkHtml + navHtml + '</nav>';
    }

    const bottomTabs = document.getElementById('ekBottomTabs');
    if (bottomTabs) {
      bottomTabs.innerHTML = navItems.map((item) => {
        const active = item.key === activeKey;
        return '<a href="' + item.href + '"><span class="navicon" style="background:' + (active ? item.fg : item.bg) + ';color:' + (active ? '#ffffff' : item.fg) + '">' + svgIcon(item.icon, 18) + '</span></a>';
      }).join('');
    }
  }

  // Schliesst eine Eltern-Registrierung ab: legt die ek_familie-Zeile an
  // (einmalig, idempotent) und löst die beim Signup gewählte Kind-Zuordnung
  // auf. Läuft entweder sofort nach signUp() (wenn die E-Mail-Bestätigung
  // im Projekt aus ist und sofort eine Session da ist) oder sonst beim
  // ersten Login danach (login.html ruft das ebenfalls auf) — beide Stellen
  // nutzen dieselbe Funktion, damit die Zuordnungslogik nur einmal existiert.
  async function vervollstaendigeRegistrierungEltern(client, session) {
    const { data: bestehend } = await client
      .from('ek_familie').select('id').eq('eltern_user_id', session.user.id).maybeSingle();
    if (bestehend) return { familieId: bestehend.id, neu: false };

    const meta = session.user.user_metadata || {};
    const { data: familie, error: famErr } = await client
      .from('ek_familie').insert({ eltern_user_id: session.user.id, name: meta.ek_name || 'Familie' })
      .select('id').single();
    if (famErr || !familie) return { familieId: null, neu: false, error: famErr };

    // Bewusst KEIN Direkt-Update mehr auf ek_kind (RLS-Sicherheitsreview):
    // jede Zuordnung läuft jetzt immer über die Bestätigung der
    // Regionaltrainer*in, auch bei vermeintlich eindeutigem Namenstreffer —
    // sonst könnte sich jede*r mit dem (nicht geheimen) Registrierungslink
    // ein beliebiges fremdes Kind aus der Liste selbst zuordnen.
    await client.from('ek_offene_registrierung').insert({
      eltern_user_id: session.user.id,
      eltern_name: meta.ek_name || 'Familie',
      kind_name_eingegeben: meta.ek_kind_name_eingegeben || '(kein Name angegeben)',
      vermuteter_kind_id: meta.ek_kind_id_choice || null,
    });
    return { familieId: familie.id, neu: true, zugeordnet: false };
  }

  window.ekShell = {
    NAV_ITEMS,
    KIND_NAV_ITEMS,
    initialenAus,
    requireEltern,
    ladeKinderMitTrainern,
    renderElternShell,
    requireKind,
    renderKindTabBar,
    ladeStreakUndLevel,
    ladeTrainerFuerKind,
    ladeAthletFuerTrainer,
    zurueckZuAthletHtml,
    renderTrainerTopbar,
    requireTrainer,
    requireElternOderTrainer,
    renderTrainerSharedShell,
    trainerNavHtml,
    trainerBottomTabsHtml,
    logoutUndWeiter,
    vervollstaendigeRegistrierungEltern,
  };
})();
