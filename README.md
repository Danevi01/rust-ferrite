# Rust Ferrite Egg für Pterodactyl

Pterodactyl-Egg für den Rust Dedicated Server auf Facepunchs **neuer Engine (Ferrite, .NET 11)**.
Ein Egg für **live** und **branch**, mit Vanilla, Oxide oder Carbon.

Stand: 20.12.2026

## Was es kann

| | |
|---|---|
| Kanäle | `live` und `branch` – Steam-Branch dahinter im Panel einstellbar |
| Engine | wird **an den Dateien erkannt** (Ferrite oder Unity), nicht am Branch-Namen |
| Frameworks | `vanilla`, `oxide`, `carbon` – passendes Paket für Engine und Kanal wird automatisch geladen |
| Updates | Rust bei jedem Start (abschaltbar), Framework nur bei neuer Version oder neuem Rust-Build |
| Branch-Wechsel | entfernt nur Engine-Dateien; `server/`, Plugins, Configs und Daten bleiben |
| Konsole | Panel-Eingaben gehen per WebRCON an den Server; **Stop** schickt `quit` (Server speichert) |
| Schutz | RCON-Passwort und Kommandozeile werden aus der Konsole gefiltert |

## Heutige Zuordnung (Dezember 2026)

| Kanal | Steam-Branch | Carbon-Release | Oxide |
|---|---|---|---|
| `live` | `new-engine` | `ferrite_new_engine_build` | `…/Oxide.Rust/ferrite/Oxide.Rust-linux.zip` |
| `branch` | `new-engine-staging` | `rustbeta_staging_ferrite_build` | `…/ferrite-staging/…`, sonst `…/ferrite/…` |

### Warum das zukunftssicher ist

Wenn Facepunch die neue Engine auf den normalen Live-Zweig bringt, wird kein neues Egg gebraucht:

1. Admin → Server → Startup: **Steam-Branch für live** auf `public` stellen (bzw. für branch `staging`).
2. Server neu starten. Das Egg merkt den Branch-Wechsel, räumt die alten Engine-Dateien weg,
   lädt neu, erkennt Ferrite an den Dateien und wählt das passende Framework-Paket.

Benennt Carbon oder Oxide ihre Releases um, lässt sich das pro Server über **Carbon-Tag** bzw.
**Oxide-URL** überschreiben.

## Einrichtung

### 1. Image

Der Workflow `.github/workflows/image.yml` baut das Image bei jeder Änderung an `docker/` und jeden
Montag neu und legt es unter `ghcr.io/danevi01/rust-ferrite:latest` ab.

Einmalig: auf GitHub unter **Packages → rust-ferrite → Package settings** die Sichtbarkeit auf
**Public** stellen, damit Wings es ohne Zugangsdaten laden kann.

Das Egg lässt sich direkt von hier importieren:
`https://raw.githubusercontent.com/Danevi01/rust-ferrite/main/egg-rust-ferrite.json`

### 2. Egg importieren

Admin → Nests → (Rust-Nest) → **Import Egg** → `egg-rust-ferrite.json`.

### 3. Server anlegen

- Allocations: Spielport als Hauptport, dazu **Query-Port**, **RCON-Port** und **Rust+ App-Port**
  als weitere Allocations, die Zahlen in die gleichnamigen Variablen eintragen.
- **Kanal** `live` oder `branch`, **Modding-Framework** wählen.
- **RCON-Passwort** ändern (nur Buchstaben, Zahlen, `.` `_` `-`, mind. 8 Zeichen).
- Speicher: mindestens 12 GB RAM, Platte großzügig (Installation mehrere GB).

Fertig, sobald die Konsole `Server startup complete` zeigt.

## Wichtige Hinweise

- **Plugins:** Ferrite nutzt .NET 11. Viele Plugins für die alte Version laufen erst nach Anpassung.
  Erst auf einem Testserver ausprobieren.
- **Oxide** hat (Stand heute) nur einen Ferrite-Build für `new-engine`. Für `branch` wird erst
  `ferrite-staging` versucht, sonst der normale Ferrite-Build. Carbon hat für beide Kanäle eigene Builds.
- **Wechsel weg von Oxide:** Oxide verändert `bin/Assembly-CSharp.dll`. Das Egg prüft die Spieldateien
  beim Wechsel automatisch per SteamCMD.
- **Spieler können erst beitreten, wenn Facepunch den passenden Client veröffentlicht.**

## Variablen

| Variable | Standard | Bedeutung |
|---|---|---|
| `RUST_CHANNEL` | `live` | `live` oder `branch` |
| `LIVE_BRANCH` | `new-engine` | Steam-Branch für live (nur Admin) |
| `BRANCH_BRANCH` | `new-engine-staging` | Steam-Branch für branch (nur Admin) |
| `FRAMEWORK` | `carbon` | `vanilla`, `oxide`, `carbon` |
| `FRAMEWORK_UPDATE` | `1` | Framework bei jedem Start prüfen |
| `CARBON_TAG` | leer | eigenes Carbon-Release-Tag |
| `OXIDE_URL` | leer | eigene Oxide-Download-URL |
| `AUTO_UPDATE` | `1` | Rust bei jedem Start aktualisieren |
| `VALIDATE` | `0` | Spieldateien bei jedem Start prüfen |
| `HOSTNAME`, `DESCRIPTION`, `SERVER_URL`, `SERVER_IMG`, `SERVER_LOGO` | | Serverlisten-Angaben |
| `MAX_PLAYERS`, `LEVEL`, `WORLD_SIZE`, `WORLD_SEED`, `MAP_URL`, `SERVER_TAGS`, `SAVEINTERVAL` | | Spiel |
| `QUERY_PORT`, `RCON_PORT`, `RCON_PASS`, `APP_PORT` | | Ports und RCON |
| `LOG_FILE` | `logs/server.log` | Log-Datei |
| `ADDITIONAL_ARGS` | leer | weitere Startparameter |
| `EGG_DEBUG` | `0` | zusätzliche Ausgaben |

## Aufbau

```
egg-rust-ferrite.json        Egg zum Import (enthält install.sh)
install.sh                   Installationsskript (Quelle, steckt bereits im Egg)
docker/Dockerfile            Image: Debian 13, .NET 11, Node.js, SteamCMD-Bibliotheken
docker/entrypoint.sh         Standard-Pterodactyl-Entrypoint
docker/rust/start.sh         Update-, Framework- und Startlogik
docker/rust/console.js       Konsole ↔ WebRCON, sauberes Stoppen
.github/workflows/image.yml  baut und veröffentlicht das Image
```

Die Start-Logik liegt im Image. Verbesserungen daran kommen also mit dem nächsten Image-Build auf
alle Server, ohne das Egg neu zu importieren.
