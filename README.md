# SAM – digitale Stempelkarten

SAM bündelt Treuekarten lokaler Geschäfte in einer mobilen App. Nutzer sammeln Stempel per NFC oder über gescannte Kassenbelege, verfolgen ihren Fortschritt und entdecken Händler auf einer Karte. Händler, Produkte, Stempel und Einlösungen werden über ein eigenes Backend verwaltet.

Das Repository enthält einen **Flutter-Prototyp für Android und iOS** sowie eine **REST-API mit PostgreSQL**. Der technische App-Ordner heißt aus der frühen Projektphase weiterhin `stempelqard_app`.

## Funktionen

- **Anmeldung:** Registrierung und Login mit E-Mail/Passwort, Google-Anmeldung nach eigener OAuth-Konfiguration und Wiederherstellung der Sitzung.
- **Stempelkarten:** Karten je Händler und Produkt, Fortschritt, vollständige Karten und Einlösen von Belohnungen.
- **NFC:** Lesen von NDEF-Tags bei geöffneter App; serverseitige Prüfung registrierter Tags, signierter beziehungsweise rotierender Tokens, Wiederverwendung und Scan-Limits.
- **Belegscanner:** Kamera, Texterkennung mit Google ML Kit, Erkennung von Händler, Belegnummer, Datum, Beträgen und Positionen sowie optionale QR-Auswertung. Erkannte Daten können vor dem Absenden geprüft werden.
- **Belegprüfung:** Abgleich mit Händlerprodukten, Duplikaterkennung und zeitliche Begrenzung der automatischen Stempelvergabe. Manuell zugeordnete Händler und als bearbeitet markierte Positionen erhalten keine automatischen Stempel.
- **Händlerkarte:** OpenStreetMap über `flutter_map`, Händlerdetails mit Produkten und Öffnungszeiten sowie optionale Standortnutzung zum Sortieren nach Entfernung.
- **Datenschutzeinstellungen:** Standortnutzung und Übermittlung von Beleg-QR-Inhalten sind in der App steuerbar. Gespeicherte Belege laufen nach 24 Stunden ab; das Backend führt regelmäßig eine Bereinigung aus.

Die Seed-Daten dienen der Entwicklung und stellen keine bestätigten Händlerkooperationen oder realen Kundenkonten dar. NFC, Kamera, Google Login und iOS benötigen jeweils eine passende Geräte- und Plattformkonfiguration.

## Screenshots

Aktuelle, freigegebene Aufnahmen der SAM-App stehen noch aus.

Für neue Aufnahmen eignen sich die Kartenübersicht, eine Händlerdetailseite und der Belegscanner mit einem synthetischen Testbeleg. Dabei ausschließlich Demo-Konten verwenden und E-Mail-Adressen, Tokens, reale Belege und genaue Nutzerstandorte ausblenden.

## Tech-Stack

| Bereich | Technologien |
| --- | --- |
| Mobile App | Flutter, Dart (SDK-Constraint `^3.7.2`), Material |
| Zustand und API | `ChangeNotifier`, eigene Service-Schicht, HTTP/JSON |
| Anmeldung | JWT, bcrypt, Google Sign-In und serverseitige ID-Token-Prüfung |
| NFC und Belege | `nfc_manager`, NDEF, Kamera, Google ML Kit für Text und Barcodes |
| Karte | `flutter_map`, OpenStreetMap, Geolocator |
| Backend | Node.js, JavaScript mit ES-Modulen, Express, Zod, Helmet |
| Datenbank | PostgreSQL, `pg`, SQL-Schema, Transaktionen |
| Tests | Flutter-Widget- und Parser-Tests; derzeit kein Backend-Testskript |

## Architektur

```mermaid
flowchart LR
    UI[Flutter-Oberflächen] --> State[StempelqardState / ChangeNotifier]
    State --> Services[Auth-, Händler-, Karten- und Beleg-Services]
    Services --> API[Express REST-API]
    API --> Domain[NFC-, Beleg- und Stempellogik]
    Domain --> DB[(PostgreSQL)]
    State --> Device[NFC / Kamera / ML Kit / Standort]
    UI --> Map[OpenStreetMap-Kartenkacheln]
    Services --> Google[Google Sign-In]
    API --> Verify[Google ID-Token-Prüfung]
```

Die App liest NFC- und Kameradaten auf dem Gerät. OCR läuft über die mobile ML-Kit-Integration; für den Belegabgleich werden erkannter Text, Positionen und gegebenenfalls QR-Inhalte an die API übertragen. Die REST-API authentifiziert Nutzer, prüft fachliche Regeln und schreibt Stempel innerhalb von Datenbanktransaktionen. Der Backend-Schlüssel für JWTs bleibt ausschließlich auf dem Server.

```text
backend/
  src/routes/       HTTP-Endpunkte für Auth, Händler, Karten, NFC und Belege
  src/services/     Fachlogik, NFC-Prüfung und Belegaufbewahrung
  src/db/           Datenbankzugriff, Schemaeinrichtung und Demo-Daten
  sql/schema.sql    Tabellen, Constraints und Indizes
stempelqard_app/
  lib/ui/           Bildschirme und Widgets
  lib/state/        Gemeinsamer App-Zustand
  lib/services/     API, NFC, OCR, Belegparser und Anmeldung
  lib/models/       Datenmodelle
  test/             Parser- und Widget-Tests
```

## Lokal starten

Benötigt werden ein Flutter-SDK mit passender Dart-Version, die Android-Entwicklungswerkzeuge beziehungsweise macOS/Xcode für iOS, Node.js mit npm und PostgreSQL. Für NFC ist ein unterstütztes physisches Gerät erforderlich. Die folgenden Befehle sind für PowerShell formuliert.

### 1. Backend konfigurieren

```powershell
git clone https://github.com/Markuss0/sam.git
cd sam/backend
npm.cmd ci
Copy-Item .env.example .env
```

In der lokalen `.env` die Verbindung zu einer **eigenen Entwicklungsdatenbank** setzen und den Platzhalter für `JWT_SECRET` durch einen zufälligen Schlüssel ersetzen. Ein Schlüssel lässt sich lokal erzeugen:

```powershell
node -e "console.log(require('node:crypto').randomBytes(48).toString('base64url'))"
```

Die Ausgabe nur lokal in `.env` eintragen. `CORS_ORIGIN` auf den benötigten Client-Ursprung begrenzen; Google Login benötigt die erlaubten Web-OAuth-Client-IDs in `GOOGLE_CLIENT_IDS`.

Für eine bereits angelegte Datenbank:

```powershell
npm.cmd run db:migrate
# Optional: ausschließlich in einer leeren lokalen Demo-Datenbank ausführen.
npm.cmd run db:seed
npm.cmd run dev
```

`GET http://localhost:3000/health` prüft auch die Datenbankverbindung. Das Seed-Skript legt ein öffentlich dokumentiertes Demo-Konto an; diese Zugangsdaten dürfen in keiner produktiven Datenbank verwendet werden.

Die optionalen Windows-Datenbankskripte und weitere API-Details stehen in der [Backend-Anleitung](backend/README.md). Diese Skripte erwarten PostgreSQL 15 im Standardpfad und richten eine lokale Instanz mit `trust`-Authentifizierung ein; sie sind ausschließlich für isolierte Entwicklung vorgesehen.

### 2. App konfigurieren

In einem zweiten Terminal aus dem Repository-Stamm:

```powershell
cd stempelqard_app
Copy-Item .env.example .env
flutter pub get
flutter run
```

In `stempelqard_app/.env` die erreichbare API-Adresse unter `SAM_API_BASE_URL` eintragen. Für den Android-Emulator ist das üblicherweise `http://10.0.2.2:3000`; ein physisches Gerät benötigt die im lokalen Netzwerk erreichbare Adresse des Entwicklungsrechners. Für öffentlich erreichbare Umgebungen HTTPS verwenden.

Die App-Konfiguration wird als Asset in APK/IPA eingebunden. Hier gehören ausschließlich öffentliche Konfigurationswerte hinein, **keine Server-Schlüssel, Passwörter oder OAuth-Client-Secrets**. Nach Änderungen neu bauen. Paketnamen, OAuth-Client-IDs, Android-SHA-Fingerprints und iOS-URL-Schema beschreibt die [App-Anleitung](stempelqard_app/README.md).

## Prüfen und bauen

Im App-Ordner:

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

Die vorhandenen Tests decken Belegparsing und die Darstellung einer Stempelkarte ab. Kamera, echtes NFC, Google Login und die vollständige API-/Datenbankintegration benötigen zusätzliche Gerätetests. Das Backend hat derzeit kein `npm test`; ein Syntaxcheck einzelner Dateien ist beispielsweise mit `node --check src/app.js` möglich.

## Entwicklungsstand und nächste Schritte

SAM ist ein Entwicklungsprototyp. Vor einem Einsatz mit echten Kunden oder wirtschaftlich einlösbaren Belohnungen sind insbesondere sichere Tokenablage auf dem Gerät, durchgängiges HTTPS, Missbrauchsschutz für Anmeldung und Belegverarbeitung sowie eine unabhängige Prüfung der Belegauthentizität erforderlich. OCR- und QR-Plausibilitätsprüfungen ersetzen keinen kryptografischen Echtheitsnachweis eines Belegs.

Abhängigkeiten vor einem Deployment prüfen und aktualisieren (`npm.cmd audit --omit=dev` im Backend). Release-Signierung, Plattformfreigaben und aktuelle SAM-Screenshots stehen ebenfalls aus. Die Android-Release-Konfiguration verwendet im aktuellen Prototyp noch den Debug-Signaturschlüssel.

Lokale `.env`-Dateien, Schlüssel, Entwicklungsdatenbanken und IDE-Zustand bleiben außerhalb von Git. Setup-Anleitung und Aufgabenliste liegen zusätzlich als Office-Dokumente im Projektstamm.
