// BETAMOVE — gemeinsames JS für alle Seiten (Nav, Footer-Jahr, Chat-Widget-Optik,
// Accordion-Helfer). Kein Framework, keine Build-Schritte.

document.addEventListener('DOMContentLoaded', () => {
  // Mobiles Menü
  const toggle = document.getElementById('navToggle');
  const links = document.getElementById('navLinks');
  if (toggle && links) {
    toggle.addEventListener('click', () => {
      const isOpen = links.classList.toggle('open');
      toggle.setAttribute('aria-expanded', String(isOpen));
    });
    links.querySelectorAll('a').forEach(a => a.addEventListener('click', () => {
      links.classList.remove('open');
      toggle.setAttribute('aria-expanded', 'false');
    }));
  }

  // Aktuelle Seite in der Navigation hervorheben (funktioniert mit und
  // ohne ".html" in der URL, da GitHub Pages beide Formen bedient).
  let here = location.pathname.split('/').pop() || '';
  here = /^index\.html$/i.test(here) ? '' : here.replace(/\.html$/i, '');
  document.querySelectorAll('[data-r="navlinks"] a').forEach(a => {
    const href = a.getAttribute('href');
    if (href === here || (here === '' && href === '/')) {
      a.setAttribute('aria-current', 'page');
    }
  });

  const yearEl = document.getElementById('year');
  if (yearEl) yearEl.textContent = new Date().getFullYear();

  // Generische Accordion-Buttons: <button class="disclosure-btn" data-accordion-target="#id">
  document.querySelectorAll('[data-accordion-target]').forEach(btn => {
    const panel = document.querySelector(btn.getAttribute('data-accordion-target'));
    if (!panel) return;
    btn.addEventListener('click', () => {
      const open = btn.getAttribute('aria-expanded') === 'true';
      btn.setAttribute('aria-expanded', String(!open));
      panel.hidden = open;
      const mark = btn.querySelector('.disclosure-mark');
      if (mark) mark.textContent = open ? '+' : '–';
    });
  });

  // Konto-Nav fürs Handy: feste Bottom-Tabbar mit den vier wichtigsten
  // Bereichen + "Mehr" für den Rest, statt Profilkarte + langer Button-Liste
  // (siehe .konto-tabbar in css/style.css). Auf JEDER konto-*.html-Seite
  // aktiv (nicht nur den 5 Seiten mit eigener Sidebar/[data-r="konto-nav"]),
  // deshalb fest verdrahtet statt aus vorhandenen Links abgeleitet — sonst
  // hätten Unterseiten wie konto-psa.html oder konto-kunde.html gar keine
  // mobile Navigation gehabt.
  (function () {
    let here = location.pathname.split('/').pop() || '';
    here = here.replace(/\.html$/i, '');
    if (here.indexOf('konto') !== 0) return;

    const ICONS = {
      home: '<path d="M3 9.5 12 3l9 6.5"></path><path d="M5 10.5V20a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-9.5"></path><path d="M9 21v-6h6v6"></path>',
      activity: '<polyline points="22 12 18 12 15 21 9 3 6 12 2 12"></polyline>',
      users: '<path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"></path><circle cx="9" cy="7" r="4"></circle><path d="M23 21v-2a4 4 0 0 0-3-3.87"></path><path d="M16 3.13a4 4 0 0 1 0 7.75"></path>',
      user: '<path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2"></path><circle cx="12" cy="7" r="4"></circle>',
      more: '<circle cx="5" cy="12" r="1"></circle><circle cx="12" cy="12" r="1"></circle><circle cx="19" cy="12" r="1"></circle>'
    };
    function iconSvg(name) {
      return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + ICONS[name] + '</svg>';
    }
    // "match" ist entweder eine genaue Seite oder ein Präfix (für Familien
    // von Unterseiten, z.B. alle konto-psa-* oder konto-kletterpartner-*).
    function isActive(entry) {
      if (here === entry.match) return true;
      return !!entry.prefix && here.indexOf(entry.match + '-') === 0;
    }

    const PRIMARY = [
      { href: 'konto', match: 'konto', prefix: false, label: 'Übersicht', icon: 'home' },
      { href: 'konto-training', match: 'konto-training', prefix: false, label: 'Training', icon: 'activity' },
      { href: 'konto-kletterpartner-anzeigen', match: 'konto-kletterpartner', prefix: true, label: 'Kletterpartner', icon: 'users' },
      { href: 'konto-profil', match: 'konto-profil', prefix: false, label: 'Profil', icon: 'user' }
    ];
    // Alles, was nicht in PRIMARY passt, landet hier (inkl. per JS
    // nachgetragenem Admin-Link, siehe js/account.js).
    const MORE = [
      { href: 'konto-qualifikationen', match: 'konto-qualifikationen', prefix: false, label: 'Qualifikationen' },
      { href: 'konto-trainerscheine', match: 'konto-trainerscheine', prefix: false, label: 'Trainerscheine' },
      { href: 'konto-lernen', match: 'konto-lernen', prefix: false, label: 'Mein Lernstand' },
      { href: 'konto-psa', match: 'konto-psa', prefix: true, label: 'PSA-Prüftool' },
      { href: 'konto-kunden', match: 'konto-kunde', prefix: true, label: 'Kundenmaterial' }
    ];
    const bar = document.createElement('nav');
    bar.className = 'konto-tabbar';
    bar.setAttribute('aria-label', 'Konto-Navigation');

    PRIMARY.forEach(p => {
      const item = document.createElement('a');
      item.className = 'konto-tabbar-item';
      item.href = p.href;
      if (isActive(p)) item.setAttribute('aria-current', 'page');
      item.innerHTML = iconSvg(p.icon) + '<span>' + p.label + '</span>';
      bar.appendChild(item);
    });

    const sheet = document.createElement('div');
    sheet.className = 'konto-tabbar-more-sheet';
    MORE.forEach(m => {
      const link = document.createElement('a');
      link.href = m.href;
      link.textContent = m.label;
      if (isActive(m)) link.setAttribute('aria-current', 'page');
      sheet.appendChild(link);
    });
    const logoutBtn = document.createElement('button');
    logoutBtn.type = 'button';
    logoutBtn.setAttribute('data-logout-btn', '');
    logoutBtn.textContent = 'Abmelden';
    sheet.appendChild(logoutBtn);

    const moreBtn = document.createElement('button');
    moreBtn.type = 'button';
    moreBtn.className = 'konto-tabbar-item';
    moreBtn.setAttribute('aria-haspopup', 'true');
    moreBtn.setAttribute('aria-expanded', 'false');
    if (MORE.some(isActive)) moreBtn.setAttribute('aria-current', 'page');
    moreBtn.innerHTML = iconSvg('more') + '<span>Mehr</span>';
    moreBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      const isOpen = sheet.classList.toggle('open');
      moreBtn.setAttribute('aria-expanded', String(isOpen));
    });
    document.addEventListener('click', (e) => {
      if (sheet.classList.contains('open') && !sheet.contains(e.target) && e.target !== moreBtn) {
        sheet.classList.remove('open');
        moreBtn.setAttribute('aria-expanded', 'false');
      }
    });
    bar.appendChild(moreBtn);

    document.body.classList.add('has-konto-tabbar');
    document.body.appendChild(sheet);
    document.body.appendChild(bar);
  })();

  // Dezenter Hinweis auf lokale Speicherung (kein Cookie-Consent-Banner,
  // da diese Seite keine Cookies setzt — siehe datenschutz.html Abschnitt 8).
  // Erscheint einmalig, bis er geschlossen wird.
  (function () {
    const KEY = 'betamove-hinweis-geschlossen';
    let dismissed = false;
    try { dismissed = localStorage.getItem(KEY) === '1'; } catch (e) {}
    if (dismissed) return;

    const notice = document.createElement('div');
    notice.className = 'privacy-notice';
    notice.setAttribute('role', 'status');
    notice.innerHTML = '<span class="privacy-notice-text">Keine Cookies, kein Tracking – nur lokaler Speicher für Login &amp; Fortschritt.</span><a href="datenschutz#local-storage">Mehr dazu</a><button type="button">Verstanden</button>';
    document.body.appendChild(notice);

    const chatFabWrap = document.querySelector('.chat-fab-wrap');
    if (chatFabWrap) chatFabWrap.classList.add('lifted');

    // Der Hinweis ist "position: fixed" und schwebt dadurch IM Content statt
    // im normalen Dokumentfluss — auf schmalen Handys bricht der Text auf
    // 2-3 Zeilen um und der Balken wird so hoch, dass er Buttons am
    // unteren Bildschirmrand (z.B. "+ Neuer Plan", "Bearbeiten") komplett
    // verdeckt und deren Klicks schluckt, obwohl sie für das Auge sichtbar
    // scheinen. Fix: dem Body am unteren Rand genau so viel Platz
    // reservieren, wie der Hinweis hoch ist, solange er sichtbar ist —
    // dadurch rutscht der eigentliche Seiteninhalt darüber und nichts
    // landet mehr unsichtbar dahinter. Höhe per ResizeObserver
    // nachführen, da sich der Zeilenumbruch bei Drehung/Resize ändert.
    function syncBodyPadding() {
      document.body.style.paddingBottom = notice.offsetHeight + 'px';
    }
    syncBodyPadding();
    let resizeObserver = null;
    if (typeof ResizeObserver === 'function') {
      resizeObserver = new ResizeObserver(syncBodyPadding);
      resizeObserver.observe(notice);
    } else {
      window.addEventListener('resize', syncBodyPadding);
    }

    notice.querySelector('button').addEventListener('click', () => {
      notice.remove();
      document.body.style.paddingBottom = '';
      if (resizeObserver) resizeObserver.disconnect();
      else window.removeEventListener('resize', syncBodyPadding);
      if (chatFabWrap) chatFabWrap.classList.remove('lifted');
      try { localStorage.setItem(KEY, '1'); } catch (e) {}
    });
  })();

  // Chat-Widget: regelbasierter Assistent (keine KI, kein Backend, keine Kosten).
  // Erkennt Stichworte in der Nutzereingabe und antwortet mit passenden,
  // fest hinterlegten Informationen zu Kursen, Material, Preisen etc.
  // Bewusst kein "Verstehen" freier Sprache — nur zuverlässiges Keyword-Matching.
  const chatFab = document.getElementById('chatFab');
  const chatPanel = document.getElementById('chatPanel');
  const chatClose = document.getElementById('chatClose');
  const chatList = document.getElementById('chatList');
  const chatForm = document.getElementById('chatForm');
  const chatInput = document.getElementById('chatInput');

  function chatSetOpen(open) {
    if (!chatPanel) return;
    chatPanel.hidden = !open;
    if (chatFab) chatFab.setAttribute('aria-expanded', String(open));
    if (open && chatInput) chatInput.focus();
  }
  if (chatFab) chatFab.addEventListener('click', () => chatSetOpen(chatPanel.hidden));
  if (chatClose) chatClose.addEventListener('click', () => chatSetOpen(false));

  function addChatMsg(text, role) {
    if (!chatList) return;
    const div = document.createElement('div');
    div.className = 'chat-msg ' + (role === 'user' ? 'user' : 'bot');
    div.textContent = text;
    chatList.appendChild(div);
    chatList.scrollTop = chatList.scrollHeight;
  }

  function chatSend(text) {
    const value = (text !== undefined ? text : chatInput.value).trim();
    if (!value) return;
    addChatMsg(value, 'user');
    if (chatInput) chatInput.value = '';
    setTimeout(async () => {
      if (window.BM_COURSES_READY) { try { await window.BM_COURSES_READY; } catch (e) {} }
      addChatMsg(bmChatReply(value), 'bot');
    }, 350);
  }

  if (chatForm) {
    chatForm.addEventListener('submit', e => {
      e.preventDefault(); // Kein Server-Versand — die Antwort kommt clientseitig aus bmChatReply()
      chatSend();
    });
  }
  document.querySelectorAll('.chat-suggestions button').forEach(btn => {
    btn.addEventListener('click', () => chatSend(btn.textContent));
  });
});

// ============================================================================
// bmChatReply — regelbasierte Antwortlogik für das Chat-Widget
// ============================================================================
// Kein KI-Modell, keine Serveranfrage: reines Keyword-Matching gegen den
// tatsächlichen Kurskatalog. Läuft komplett im Browser, verursacht keine
// laufenden Kosten. Die Kursdaten kommen aus js/courses-data.js (gemeinsame
// Quelle mit kurse und anmeldung) — hier nichts mehr doppelt pflegen.

function bmChatReply(raw) {
  const t = raw.toLowerCase();
  const has = (...words) => words.some(w => t.indexOf(w) > -1);
  const COURSES = window.BM_COURSES.filter(c => !c.isPaket);

  function courseLine(c) {
    return c.title + ' (' + c.level + ', ' + c.dauer + ', ' + window.BM_EUR(c.price) + ')';
  }

  // 1) Konkreter Kurs + Material/Ausrüstungsfrage
  const materialFrage = has('material', 'ausrüstung', 'ausruestung', 'equipment', 'mitbringen', 'was brauche', 'brauche ich');
  const genannterKurs = COURSES.find(c => has(...c.keywords));
  if (materialFrage && genannterKurs) {
    return 'Für „' + genannterKurs.title + '“ brauchst du: ' + genannterKurs.equipment.join(', ') + '.\n\nMehr Details findest du auf kurse unter „Alle Details“.';
  }

  // 2) Bildungsurlaub
  if (has('bildungsurlaub', 'bildungszeit', 'bildungsfreistellung', 'arbeitgeber bezahlt')) {
    return 'Bildungsurlaub ist gesetzlicher Extraurlaub für Weiterbildung, zusätzlich zum normalen Urlaub – geregelt pro Bundesland, entscheidend ist dein Arbeitsort. Unsere Wochenkurse (5 Tage, mind. 6 Unterrichtsstunden/Tag) erfüllen die üblichen Anforderungen der Landesgesetze. Alle Infos, den Anspruch je Bundesland und die Unterlagen für deinen Arbeitgeber findest du auf bildungsurlaub.';
  }

  // 3) Rabatt / Studierende / Azubis
  if (has('rabatt', 'ermäßig', 'ermaessig', 'vergünstig', 'verguenstig', 'student', 'azubi', 'auszubildende')) {
    return 'Studierende, Azubis, FSJler*innen und Menschen in vergleichbaren Bildungswegen bekommen bei uns vergünstigte Kursgebühren. Wichtig: das schon im Anmeldeformular angeben und zum Kurs einen gültigen Nachweis (z. B. Studi- oder Azubi-Ausweis) mitbringen — nur so kann der Rabatt gewährt werden.';
  }

  // 4) Neu / Anfänger / Einsteiger / allgemeine Kursempfehlung
  const neuSignal = has('neu im klettern', 'neu beim klettern', 'anfänger', 'anfaenger', 'einsteiger', 'beginner', 'fange an zu klettern', 'will klettern lernen');
  const nullErfahrung = has('noch nie geklettert', 'noch nie', 'komplett neu', 'keine erfahrung', 'null erfahrung', 'zum ersten mal', 'erstes mal klettern', 'gar nicht geklettert');
  const hallenErfahrung = has('vorstieg', 'kletterhalle', 'in der halle', 'schon erfahrung', 'halle klettere', '5. grad', 'fünften grad');
  const empfehlungsFrage = has('kurs empfehlen', 'welcher kurs', 'welchen kurs', 'kurs passt', 'kurs würdest du', 'kurs wuerdest du', 'was empfiehlst du');
  if (neuSignal || nullErfahrung || empfehlungsFrage) {
    const halleCourse = COURSES.find(c => c.id === 'halle');
    if (nullErfahrung && !hallenErfahrung) {
      return 'Ehrlich gesagt: Unsere aktuellen Kurse setzen etwas Vorerfahrung voraus (mindestens Vorstiegsklettern im 5. Grad in der Kletterhalle). Hast du noch nie geklettert, empfehlen wir dir zuerst ein paar Einheiten in einer Kletterhalle vor Ort, um Grundtechnik und Vorstieg zu lernen. Sobald du dort sicher im Vorstieg kletterst, ist „' + halleCourse.title + '“ (' + halleCourse.dauer + ', ' + window.BM_EUR(halleCourse.price) + ') genau dein nächster Schritt zu uns – meld dich dann gerne nochmal über kontakt.';
    }
    return 'Kletterst du schon im Vorstieg in der Kletterhalle, ist „' + halleCourse.title + '“ dein perfekter Einstieg bei uns (' + halleCourse.dauer + ', ' + window.BM_EUR(halleCourse.price) + ', ' + halleCourse.ort + ') – der Klassiker für alle, die von drinnen nach draußen wollen. Hast du dagegen noch gar keine Klettererfahrung, empfehlen wir dir zuerst ein paar Einheiten in einer Kletterhalle, bevor unsere Kurse Sinn ergeben. Details und Anmeldung: kurse.';
  }

  // 5) Sicherungs-Update / Auffrischung
  const updateCourse = COURSES.find(c => c.id === 'update');
  if (has(...updateCourse.keywords)) {
    return updateCourse.teaser + ' (' + updateCourse.dauer + ', ' + window.BM_EUR(updateCourse.price) + ', ' + updateCourse.date + '). Voraussetzung: ' + updateCourse.voraussetzungen.join(', ') + '. Mehr auf kurse.';
  }

  // 6) Sturz / Angst
  const sturzCourse = COURSES.find(c => c.id === 'sturz');
  if (has(...sturzCourse.keywords)) {
    return sturzCourse.teaser + ' (' + sturzCourse.dauer + ', ' + window.BM_EUR(sturzCourse.price) + ', ' + sturzCourse.date + '). Voraussetzung: ' + sturzCourse.voraussetzungen.join(', ') + '. Mehr auf kurse.';
  }

  // 7) Mobile Sicherung / Cams
  const mobilCourse = COURSES.find(c => c.id === 'mobil');
  if (has(...mobilCourse.keywords)) {
    return mobilCourse.teaser + ' (' + mobilCourse.dauer + ', ' + window.BM_EUR(mobilCourse.price) + '). Voraussetzung: ' + mobilCourse.voraussetzungen.join(', ') + '. Mehr auf kurse.';
  }

  // 8) Bewegungstechnik
  const technikCourse = COURSES.find(c => c.id === 'technik');
  if (has(...technikCourse.keywords)) {
    return technikCourse.teaser + ' (' + technikCourse.dauer + ', ' + window.BM_EUR(technikCourse.price) + ', ' + technikCourse.date + '). Offen für alle Level. Mehr auf kurse.';
  }

  // 9) Mehrseillängen (ohne "neu", s.o.)
  const mslCourse = COURSES.find(c => c.id === 'msl');
  if (has(...mslCourse.keywords)) {
    return mslCourse.teaser + ' (' + mslCourse.dauer + ', ' + window.BM_EUR(mslCourse.price) + '). Voraussetzung: ' + mslCourse.voraussetzungen.join(', ') + '. Mehr auf kurse.';
  }

  // 10) Irgendein anderer Kurs beim Namen genannt (allgemeine Infofrage)
  if (genannterKurs) {
    return genannterKurs.teaser + ' (' + genannterKurs.dauer + ', ' + window.BM_EUR(genannterKurs.price) + '). Voraussetzung: ' + genannterKurs.voraussetzungen.join(', ') + '. Mehr auf kurse.';
  }

  // 11) Preise generell
  if (has('preis', 'kosten', 'wie teuer', 'was kostet')) {
    return 'Unsere Kurspreise im Überblick:\n' + COURSES.map(c => '• ' + courseLine(c)).join('\n') + '\n\nStudierende und Azubis bekommen Rabatt (Nachweis vor Ort). Alle Details: kurse.';
  }

  // 12) Termine generell — dynamisch aus den echten Kursdaten, damit die
  // Antwort nie wieder veraltet, wenn sich ein Termin ändert.
  if (has('termin', 'wann ist', 'nächste kurs', 'naechste kurs', 'wann findet')) {
    const terminiert = COURSES.filter(c => c.sortDate).sort((a, b) => a.sortDate.localeCompare(b.sortDate));
    const ohneTermin = COURSES.filter(c => !c.sortDate);
    let antwort = 'Feste Termine: ' + terminiert.map(c => '„' + c.title + '“ (' + c.date + ')').join(', ') + '.';
    if (ohneTermin.length) antwort += ' Bei ' + ohneTermin.map(c => '„' + c.title + '“').join(' und ') + ' stimmen wir den Termin individuell mit dir ab.';
    antwort += ' Aktuelle Termine und Buchung: kurse bzw. direkt anmeldung.';
    return antwort;
  }

  // 13) Kontakt / Team
  if (has('kontakt', 'team', 'wer seid ihr', 'anrufen', 'telefon', 'email', 'e-mail')) {
    return 'Am schnellsten erreichst du uns über das Kontaktformular auf kontakt oder per E-Mail an info@betamove.de. Wer hinter BETAMOVE steckt, siehst du auf team.';
  }

  // 14) Reine Begrüßung
  if (/\b(hallo|hi|hey|moin|servus)\b/.test(t) && t.length < 20) {
    return 'Hi! Frag mich zum Beispiel nach einer Kursempfehlung, nötigem Material, Preisen oder Bildungsurlaub – oder schau direkt auf kurse vorbei.';
  }

  // 15) Fallback
  return 'Dazu habe ich noch keine feste Antwort — ich bin ein einfacher Regel-Assistent, kein freies KI-System. Schau gerne auf kurse oder wissen vorbei, oder schreib uns direkt über kontakt, dann meldet sich ein Mensch bei dir.';
}

// Kleine gemeinsame Hilfsfunktion für Lernfortschritt (Wissensplattform),
// bewusst nur im Browser gespeichert — ohne Konto/Backend.
const bmProgress = {
  key: 'betamove-progress',
  read() {
    try { return JSON.parse(localStorage.getItem(this.key) || '{}'); } catch (e) { return {}; }
  },
  // kind/opts sind optional: Artikel-Seiten rufen einfach markDone(id) auf
  // (Standard: kind "artikel"). Quiz- und Prüfungsseiten übergeben zusätzlich
  // kind: "quiz"/"pruefung" und opts: {score, total, passed}, damit im Konto
  // (falls eingeloggt) das echte Ergebnis landet statt nur "erledigt".
  markDone(id, kind, opts) {
    try {
      const data = this.read();
      data[id] = true;
      localStorage.setItem(this.key, JSON.stringify(data));
    } catch (e) { /* localStorage kann in Privat-Modus fehlschlagen — dann bleibt es unmarkiert */ }
    // Zusätzlich mit dem Konto synchronisieren, falls eingeloggt (js/account.js).
    // Ohne Konto passiert hier nichts — rein lokal wie bisher.
    try { if (window.bmSyncLernfortschritt) window.bmSyncLernfortschritt(id, kind || 'artikel', opts); } catch (e) {}
  },
  // Nur lokal merken, ohne Supabase-Sync — für Prüfungsseiten (js/exam.js),
  // die ihr Ergebnis stattdessen über die serverseitige Auswertung
  // (bmSubmitExam/submit_pruefung) eintragen lassen.
  markDoneLocal(id) {
    try {
      const data = this.read();
      data[id] = true;
      localStorage.setItem(this.key, JSON.stringify(data));
    } catch (e) {}
  },
  isDone(id) {
    return !!this.read()[id];
  }
};
