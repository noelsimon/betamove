# BETAMOVE — Website

Statische Website für BETAMOVE (Kletterschule Leipzig: Kurse, Ausbildung, Bildungsurlaub,
Wissensplattform). Reines HTML/CSS/JS, kein Build-Schritt, kein Framework — bewusst so gehalten,
damit der Inhalt später leicht in WordPress übernommen werden kann (siehe unten).

Diese Fassung ersetzt eine frühere, kleinere Platzhalter-Version des Repos durch das
tatsächliche, fertige Design (ursprünglich als Claude-Design-Canvas-Export geliefert) mit den
echten Texten, Kursen, Preisen und Seiten der Seitenbetreiberin.

## Seitenstruktur

Marketing- und Infoseiten:

```
index.html                      Startseite
kurse.html                       Kursübersicht mit Suche/Filtern
anmeldung.html                   Kursanmeldung (4-Schritte-Formular, schreibt per Supabase in
                                  `kursanmeldungen` — echte Zugangsdaten fehlen noch, siehe unten)
ausbildung.html                  Ausbildungskonzept, Module, Jahrespakete
bildungsurlaub.html              Bildungsurlaub: Wochenkurse, Anspruch nach Bundesland, FAQ
bildungsurlaub-antrag.html       Antrag erstellen (4-Schritte-Formular mit Live-Briefvorschau)
team.html                        Team
ueber-uns.html                   Über BETAMOVE
kontakt.html                     Kontaktformular (schreibt per Supabase in `kontaktanfragen`;
                                  kein Newsletter-Formular mehr)
agb.html / impressum.html / datenschutz.html / widerruf.html   Rechtstexte
```

Wissensplattform (kostenlos nutzbar, Fortschritt nur im Browser via `localStorage`):

```
wissen.html                       Übersicht: Suche, Filter, Themenbereiche, Fortschritt
wissen-thema-*.html                6 Themenseiten (sichern, fels, alpin, training, natur, freizeit)
artikel-*.html                     6 Artikel (inkl. artikel-halle-an-den-fels.html als Langform)
quiz-sichern.html / quiz-fels.html Zwei interaktive Quiz (rein im Browser ausgewertet)
pruefung-sicherungsschein.html     Interaktive Online-Prüfung (8 Fragen)
```

Konto-Bereich (Design-Vorschau, siehe Hinweis unten):

```
login.html                        Anmelden / Konto erstellen (Formulare senden noch nirgends hin)
konto.html                        Dashboard-Übersicht
konto-qualifikationen.html        Qualifikationen im Detail
konto-lernen.html                 Lernstand
konto-profil.html                 Profildaten
```

Eltern-Plattform Sachsen-Grundlagenkader (`sachsen-kader/`): eigenständiger Bereich für die
Familien, Trainer*innen und Kinder des DAV-Landesverband-Sachsen-Grundlagenkaders — **bewusst
getrennt** vom bestehenden Kader-Bereich (`supabase/schema-kader.sql`, Tabellen `kader_*`,
`konto.html`/`js/account.js`). Beide Systeme laufen parallel nebeneinander, ohne sich zu berühren:
eigenes Supabase-Schema (`supabase/schema-eltern-kader.sql`, Tabellen-Präfix `ek_`), eigene
Supabase-Auth-Clients mit eigenen Storage-Keys (`js/sachsenkader-client.js`) und eine eigene
Edge Function (`supabase/functions/ek-kind-account`) für Kinder-Zugänge. Das ist kein Duplikat
oder veralteter Rest — wer hier aufräumt, sollte beide Bereiche als getrennte Produkte behandeln.

```
sachsen-kader/login.html                  Anmelden (Eltern/Trainer*in) + Trainer-Selbstregistrierung
sachsen-kader/kind-login.html             Anmelden fürs Kind (nur Benutzername + Passwort)
sachsen-kader/registrieren.html           Eltern-Registrierung (ein Link für den ganzen Kader)
sachsen-kader/uebersicht.html             Eltern-Startseite
sachsen-kader/kommunikation.html          Ankündigungen + Direktnachricht an die Regionaltrainer*in
sachsen-kader/dokumente.html              Dokumente mit Kategorie-Filter + Lese-Quittungen
sachsen-kader/termine.html                Termine (Liste/Kalender), RSVP, ICS-Download
sachsen-kader/trainingsplan.html          Trainingsplan (Eltern- UND Kind-Ansicht, eine Datei)
sachsen-kader/austausch.html              Beiträge Kind <-> Trainer*in (Eltern nur lesend)
sachsen-kader/kinder-verwalten.html       Kind-Zugänge anlegen/zurücksetzen (ruft die Edge Function)
sachsen-kader/kind-start.html             Start-Dashboard fürs Kind
sachsen-kader/regionaltrainer.html        Trainer-Dashboard (Regionaltrainer*in: alles; sonst nur eigene Athlet*innen)
sachsen-kader/trainingsplan-bearbeiten.html  Trainingsplan pflegen (Wochen, Tage, Fokus, Hinweise)
sachsen-kader/konzept.html                GK-Konzept: FAQ + Volltext (Platzhalter-Inhalt, siehe unten)

js/sachsenkader-client.js          Drei Supabase-Clients (Eltern/Trainer/Kind), je eigener Storage-Key
js/sachsenkader-shell.js           Gemeinsame Topbar/Sidebar/Tab-Leiste + Session-Helfer für obige Seiten
css/sachsenkader.css               Eigene Optik (Farben entsprechen css/style.css-Tokens als Hex-Werte)
supabase/schema-eltern-kader.sql   Tabellen `ek_*` + Row-Level-Security (einmalig im SQL-Editor ausführen)
supabase/functions/ek-kind-account  Edge Function: Kind-Zugang anlegen/Passwort zurücksetzen (Service-Role,
                                    daher nur hier und nie im Browser — Deploy: siehe Datei-Kommentar)
```

**Vor dem ersten Einsatz nötig** (keins davon kann aus dieser Session heraus ausgeführt werden):

1. `supabase/schema-eltern-kader.sql` einmalig im Supabase SQL-Editor ausführen.
2. Storage-Bucket `ek-dokumente` im Supabase-Dashboard anlegen (privat, nicht öffentlich).
3. Edge Function deployen: `supabase functions deploy ek-kind-account` (braucht keine manuell
   gesetzten Secrets — `SUPABASE_URL`/`SUPABASE_SERVICE_ROLE_KEY`/`SUPABASE_ANON_KEY` stellt
   Supabase automatisch bereit).
4. Die/den erste(n) Regionaltrainer*in per SQL markieren (Kommentar am Ende von
   `schema-eltern-kader.sql` zeigt das passende `update`-Statement) — danach kann sie/er weitere
   Trainer*innen zuordnen.

**Bekannte, bewusste Abweichungen vom ursprünglichen Mockup** (Stand dieser Umsetzung — der
Qualität/Sicherheit halber in Kauf genommen, nicht vergessen):

- "Kalender abonnieren" (ICS) ist ein einmaliger Download, kein live abonnierbarer Feed.
- Trainer-Selbstregistrierung auf `login.html` ist neu (im Mockup nicht vorgesehen) — ohne sie
  gäbe es keinen Weg, den allerersten Trainer-Account anzulegen.
- `kind-login.html` ist eine neue Seite (das Mockup ging von einer bereits eingeloggten
  Kind-Sitzung aus, ohne eigenes Login-Artboard dafür zu entwerfen).
- "Passwort anzeigen" zeigt nur ein Passwort, das in der aktuellen Browser-Sitzung gerade
  neu gesetzt wurde — ein echtes Supabase-Auth-Konto gibt ein einmal gesetztes Passwort aus
  Sicherheitsgründen nicht erneut im Klartext heraus. "Passwort zurücksetzen" funktioniert
  immer.
- Das Dokument-Upload in `regionaltrainer.html` ist immer kaderweit sichtbar — eine
  Pro-Kind-Sichtbarkeit (wie im Mockup angedeutet) hätte eine zusätzliche Spalte im Schema
  gebraucht und wurde bewusst weggelassen.
- Die Kategorien-Liste in Dokumente ist fest (3 Kategorien, per Datenbank-Constraint) statt frei
  verwaltbar wie im Mockup.
- Die "(Eltern-Ansicht ↗)"-Links im Trainer-Dashboard führen auf `dokumente.html`/`termine.html`/
  `kommunikation.html`, die aktuell nur eine Eltern-Session akzeptieren — ein eingeloggter
  Trainer landet dort auf der Login-Seite. Für echten Lesezugriff müssten diese drei Seiten noch
  um einen Trainer-Zweig erweitert werden (wie bei `trainingsplan.html`/`austausch.html` bereits
  geschehen).
- `konzept.html` zeigt Platzhalter-Text (FAQ + Abschnitte aus dem Mockup) ohne Datenbank-Anbindung
  — wartet auf das echte Dokument vom Landesverband.

Gemeinsame Dateien:

```
css/style.css              Gesamtes Styling (Design-Tokens, Farben, Buttons, Komponenten oben in der Datei)
js/main.js                 Mobiles Menü, aktive Nav-Markierung, Chat-Widget-Optik, Accordion-Helfer,
                            kleine Lernfortschritts-Hilfsfunktion (bmProgress, nutzt nur localStorage)
js/supabase-config.js      Supabase-URL + anon key — aktuell Platzhalter, siehe unten
js/supabase-client.js      Baut daraus (defensiv, ohne zu crashen) den Supabase-Client für
                            anmeldung.html und kontakt.html
supabase/schema.sql        Tabellen + Row-Level-Security für Supabase, einmalig im SQL-Editor
                            des Supabase-Projekts auszuführen (siehe unten)
assets-min/                Bild- und Videodateien (siehe assets-min/README.md — Ordner ist absichtlich leer)
.github/workflows/deploy-pages.yml   Deployment nach GitHub Pages
```

Jede Seite bindet Header, Footer und den Chat-Widget-Baustein identisch als eigenständiges HTML
ein (kein Template-System) — Änderungen an Navigation oder Footer müssen deshalb in jeder Datei
einzeln nachgezogen werden. Das ist bewusst so gehalten (siehe "Kein Build-Schritt" oben).

## Vor der Veröffentlichung unbedingt anpassen

1. **Supabase-Zugangsdaten in `js/supabase-config.js`**: Die Formulare auf `anmeldung.html` und
   `kontakt.html` schreiben per Supabase-JS-Client (CDN, kein Build-Schritt) direkt in eine
   Supabase-Tabelle — es wird kein Formspree oder anderer Drittanbieter mehr gebraucht. Dafür
   nötig:
   1. Ein Supabase-Projekt anlegen (EU-Region empfohlen) — das ist Kontoerstellung und kann nicht
      automatisiert werden.
   2. In `js/supabase-config.js` die beiden Platzhalter `DEINE-SUPABASE-PROJECT-URL` und
      `DEIN-SUPABASE-ANON-KEY` durch die echten Werte aus dem Supabase-Dashboard ersetzen
      (Project Settings → API → "Project URL" bzw. "anon public" Key — **nicht** den
      `service_role`-Key verwenden, der hebelt die Zugriffsbeschränkung komplett aus).
   3. Den kompletten Inhalt von `supabase/schema.sql` einmalig im Supabase SQL-Editor ausführen
      (legt die Tabellen `kursanmeldungen` und `kontaktanfragen` inkl. Row-Level-Security an —
      Details und Sicherheitshinweise stehen als Kommentare in der Datei).

   Ohne echte Werte in `js/supabase-config.js` zeigen beide Formulare beim Absenden einen
   sauberen Hinweis ("nicht verbunden") statt Daten zu verlieren oder mit einem kaputten
   JavaScript-Fehler abzubrechen.
2. **Bilder und Video in `assets-min/`**: Beim Export aus Claude Design waren keine echten
   Bilddateien dabei, nur die Pfade dazu. Die vollständige Liste der erwarteten Dateinamen
   (Logo, Hero-Video, Kursbilder, Teamfotos, Ausbildungskonzept-Diagramm usw.) steht in
   `assets-min/README.md`. Sobald die echten Dateien mit denselben Namen dort abgelegt werden,
   funktioniert alles ohne Codeänderungen.
3. **Drei Partnerlogos** auf der Startseite (Abschnitt „Unsere Kooperationen“) sind aktuell
   gestrichelte Platzhalter-Boxen — sobald echte Partnerlogos vorliegen, die drei
   `<div>`-Platzhalter in `index.html` durch `<img>`-Tags ersetzen.
4. **Team-Platzhalter** in `team.html`: Noels und Annas persönliche Texte sowie die
   „Lieblingsgebiet/Lieblingskurs“-Angaben sind noch mit `[z. B. …]`-Platzhaltern markiert und
   sollten von den beiden selbst geschrieben werden.
5. **Datenschutzerklärung/Formular-Text** nochmal von einer Person mit Rechtskenntnis prüfen
   lassen (Pflicht bei Kontakt-/Anmeldeformularen in Deutschland).

## Datenschutz & Informationssicherheit

Konzept, Verarbeitungsverzeichnis, Löschkonzept und offene Befunde: `docs/datenschutz/DATENSCHUTZ-KONZEPT.md`.

- **Keine externen Ressourcen:** Schrift (`fonts/`, Poppins, OFL) und Supabase-Bibliothek
  (`js/vendor/`) werden lokal ausgeliefert. Neue externe Dienste nur nach Change-Gate (Konzept 6.1).
- **Bilder vor dem Hochladen bereinigen:** `python3 scripts/bild-metadaten-entfernen.py assets-min/<datei>`
  (entfernt GPS, Kameradaten, Namen — verlustfrei).
- **Automatischer Check:** `python3 scripts/datenschutz-check.py` — läuft auch als GitHub Action
  bei jedem Push und monatlich. Rot = nicht veröffentlichen.
- Der Deploy-Workflow veröffentlicht nur die Website-Dateien, nicht `supabase/`, `scripts/`, `docs/` oder `*.md`.

## GitHub Pages aktivieren (einmalig, manuell)

Der Workflow `.github/workflows/deploy-pages.yml` deployt automatisch bei jedem Push auf `main`.
Damit das greift, muss einmalig in den Repo-Einstellungen aktiviert werden:

**Settings → Pages → Source → „GitHub Actions“**

Das kann nur ein Mensch mit Repo-Zugriff anklicken — kein Automatisierungs-Tool kann das für dich
erledigen.

## Wichtig: keine echten Nutzerdaten in diesem Repo speichern

Git-Historie vergisst nichts. Anmeldungen, Kontaktanfragen und alles, was Nutzer*innen über
Formulare eingeben, darf deshalb nie als Datei ins Repo committet werden — diese Daten laufen
ausschließlich über Supabase (Tabellen `kursanmeldungen` und `kontaktanfragen`, siehe oben).

## Konto, Quiz-Nachweise und Zertifikate: aktuell nur Design-Vorschau

Die Seiten `login.html`, `konto*.html`, die Online-Prüfung sowie die Kommentarbereiche unter den
Wissensartikeln zeigen bereits das fertige Design und teils funktionierende Interaktionen
(Quiz/Prüfung werten clientseitig aus, Formulare validieren) — aber **es gibt noch kein echtes
Backend dahinter**. Diese Seiten tragen deshalb einen kleinen Hinweis-Banner
("Vorschau — … folgt mit Supabase-Anbindung"), und ihre Formulare (Login, Registrierung,
Profil speichern, Kommentar schreiben) brechen den Submit bewusst ab, statt Daten irgendwohin zu
schicken.

**Geplanter Weg:** [Supabase](https://supabase.com) für Authentifizierung (Login/Registrierung)
und Datenbank (Qualifikationen, Prüfungsnachweise, Kommentare, Profil, Lernfortschritt über
Geräte hinweg). Sobald das steht, ersetzen die `alert(...)`-Platzhalter in den `<script>`-Blöcken
der Konto-/Login-/Kommentar-Bereiche echte Supabase-Aufrufe, und der Vorschau-Banner kann
entfernt werden. Die reinen Wissensplattform-Inhalte (Artikel, Quiz, Prüfungsfragen) funktionieren
schon jetzt clientseitig und bräuchten für den anonymen Gebrauch kein Backend — nur das
Konto-Andocken (Nachweise dauerhaft & geräteübergreifend speichern) fehlt noch.

Für Kursbuchung/Bezahlung und die Kursverwaltung selbst (nicht Teil dieses Repos) bleibt
zusätzlich ein weiterer Baustein offen, z. B. eine externe Buchungslösung oder ein eigenes
kleines Backend — je nachdem, was die Betreiberin bevorzugt.

## Tischtennis-Turnier (privat): `turnier.html`

Unverlinkte, öffentliche Seite (`noindex`) für ein privates Turnier: `https://betamove.de/turnier`.
Jeder mit dem Link sieht Spiele, Tabelle und Teams und kann Ergebnisse eintragen. Spieler,
Spielstärken (1–10) und Team-Auslosung nur mit PIN der Turnierleitung (Tab „Leitung“).

- Einrichtung: `supabase/schema-turnier.sql` im Supabase SQL-Editor ausführen — vorher dort die
  PIN (`HIER-PIN-EINTRAGEN`) ersetzen. Danach `supabase/schema-turnier-v2.sql` ausführen
  (Selbst-Anmeldung, Teamnamen; Spielstärke ist dann per Spaltenrecht für Gäste unsichtbar).
- Ablauf: Leitung zeigt den QR-Code (Tab „Leitung“) → Gäste melden sich mit Namen + Selbst-
  einschätzung an → Leitung passt Stärken an und lost aus → jeder sieht „Dein Team“, vergibt
  einen Teamnamen und trägt Ergebnisse über +/− und „Ergebnis bestätigen“ ein.
- QR-Code wird lokal erzeugt (`js/vendor/qrcode-generator-1.4.4`, MIT). Das Handy merkt sich die
  eigene Spieler-ID im Local Storage (`turnier-ich-…`).
- Ausprobieren ohne Datenbank: `turnier.html?demo=1` (nur im Browser gespeichert, PIN `demo`).
- Teams: viele Zufallsstarts + Tauschoptimierung, minimiert die Unterschiede der Team-Durchschnitte
  (stark + schwach zusammen). Danach jeder gegen jeden, optional Spiel um Platz 3 und Finale.
- Logik + Oberfläche: `js/turnier.js`. Aufräumen nach dem Turnier: siehe Ende der SQL-Datei.
