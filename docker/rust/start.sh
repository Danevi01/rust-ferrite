#!/bin/bash
# =============================================================================
#  Rust Ferrite Egg – Start-, Update- und Framework-Logik
#  Läuft bei jedem Serverstart im Container (aufgerufen von console.js).
#
#  Zukunftssicher, weil:
#   - "live" und "branch" nur Kanäle sind; welcher Steam-Branch dahinter steckt,
#     steht in den Panel-Variablen LIVE_BRANCH / BRANCH_BRANCH (ohne neues Egg änderbar)
#   - die Engine (Ferrite oder Unity) an den Dateien erkannt wird, nicht am Branch-Namen
#   - Carbon-Tag und Oxide-URL pro Server überschrieben werden können
# =============================================================================
set -uo pipefail

cd /home/container || exit 1
export HOME=/home/container

APPID=258550
STATE=".rustegg"
mkdir -p "$STATE" logs

c_info=$'\e[36m'; c_warn=$'\e[33m'; c_err=$'\e[31m'; c_off=$'\e[0m'
log()  { echo "${c_info}[Egg]${c_off} $*"; }
warn() { echo "${c_warn}[Egg]${c_off} $*"; }
err()  { echo "${c_err}[Egg]${c_off} $*"; }

# --------------------------------------------------------------------------- #
#  Variablen (mit Standardwerten)
# --------------------------------------------------------------------------- #
CHANNEL="${RUST_CHANNEL:-live}"
LIVE_BRANCH="${LIVE_BRANCH:-new-engine}"
BRANCH_BRANCH="${BRANCH_BRANCH:-new-engine-staging}"
FRAMEWORK="${FRAMEWORK:-vanilla}"
FRAMEWORK_UPDATE="${FRAMEWORK_UPDATE:-1}"
AUTO_UPDATE="${AUTO_UPDATE:-1}"
VALIDATE="${VALIDATE:-0}"
CARBON_TAG="${CARBON_TAG:-}"
OXIDE_URL="${OXIDE_URL:-}"
LOGFILE="${LOG_FILE:-logs/server.log}"
EGG_DEBUG="${EGG_DEBUG:-0}"

case "$CHANNEL" in
    branch) BRANCH="$BRANCH_BRANCH" ;;
    live)   BRANCH="$LIVE_BRANCH" ;;
    *)      err "Unbekannter Kanal '$CHANNEL' (erlaubt: live, branch)."; exit 1 ;;
esac
[ -z "$BRANCH" ] && BRANCH="public"

case "$FRAMEWORK" in
    vanilla|oxide|carbon) ;;
    *) err "Unbekanntes Framework '$FRAMEWORK' (erlaubt: vanilla, oxide, carbon)."; exit 1 ;;
esac

log "Kanal: ${CHANNEL} → Steam-Branch: ${BRANCH} | Framework: ${FRAMEWORK}"

# --------------------------------------------------------------------------- #
#  Hilfsfunktionen
# --------------------------------------------------------------------------- #
state_get() { [ -f "$STATE/$1" ] && cat "$STATE/$1" || true; }
state_set() { printf '%s' "$2" > "$STATE/$1"; }

detect_engine() {
    if [ -f bin/Assembly-CSharp.dll ] || [ -f bin/Ferrite.Engine.dll ] || [ -d bin/linux-x64 ]; then
        echo ferrite
    elif [ -d RustDedicated_Data ]; then
        echo unity
    else
        echo none
    fi
}

build_id() {
    local acf="steamapps/appmanifest_${APPID}.acf"
    [ -f "$acf" ] && grep -oP '"buildid"\s*"\K[0-9]+' "$acf" | head -n1 || echo ""
}

# Entfernt nur Engine-Dateien. Spielstände (server/), Plugins, Configs und Daten bleiben.
clean_engine_files() {
    warn "Steam-Branch gewechselt – entferne alte Engine-Dateien (Spielstände, Plugins und Configs bleiben)."
    rm -rf RustDedicated RustDedicated_Data RustCarbonDedicated bin UnityPlayer.so \
           steamapps/appmanifest_${APPID}.acf steamapps/downloading \
           carbon/managed carbon/ferrite carbon/native carbon/tools oxide/.oxide \
           preload/Carbon.Ferrite.dll local/preload carbon.sh
    find . -maxdepth 1 -type f -name '*.so' -delete
    rm -f "$STATE/fw_hash" "$STATE/fw_name" "$STATE/fw_build"
}

ensure_steamcmd() {
    if [ ! -x steamcmd/steamcmd.sh ]; then
        log "Lade SteamCMD …"
        mkdir -p steamcmd
        curl -fsSL https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz \
            | tar -xz -C steamcmd || { err "SteamCMD konnte nicht geladen werden."; return 1; }
    fi
}

steam_update() {
    local validate="$1" attempt out
    ensure_steamcmd || return 1
    local args=(+force_install_dir /home/container +login anonymous +app_update "$APPID")
    [ "$BRANCH" != "public" ] && args+=(-beta "$BRANCH")
    [ "$validate" = "1" ] && args+=(validate)
    args+=(+quit)

    for attempt in 1 2 3; do
        log "SteamCMD: Rust (${BRANCH}) aktualisieren$([ "$validate" = "1" ] && echo ' + prüfen') – Versuch ${attempt}/3"
        out="$(./steamcmd/steamcmd.sh "${args[@]}" 2>&1 | tee /dev/stderr)"
        if grep -q "Success! App '${APPID}'" <<<"$out"; then
            mkdir -p "$HOME/.steam/sdk32" "$HOME/.steam/sdk64"
            cp -f steamcmd/linux32/steamclient.so "$HOME/.steam/sdk32/" 2>/dev/null || true
            cp -f steamcmd/linux64/steamclient.so "$HOME/.steam/sdk64/" 2>/dev/null || true
            return 0
        fi
        sleep 3
    done
    err "SteamCMD meldet keinen Erfolg. Speicherplatz und Branch-Namen '${BRANCH}' prüfen."
    return 1
}

# Liefert mögliche Download-URLs für das Framework (erste funktionierende gewinnt)
framework_urls() {
    local engine="$1" tag a
    case "${FRAMEWORK}:${engine}" in
        carbon:ferrite)
            tag="$CARBON_TAG"
            if [ -z "$tag" ]; then
                [ "$CHANNEL" = "branch" ] && tag="rustbeta_staging_ferrite_build" || tag="ferrite_new_engine_build"
            fi
            for a in Carbon.Linux.Release.Ferrite.tar.gz Carbon.Linux.Debug.Ferrite.tar.gz \
                     Carbon.Linux.Release.tar.gz Carbon.Linux.Debug.tar.gz; do
                echo "https://github.com/CarbonCommunity/Carbon/releases/download/${tag}/${a}"
            done ;;
        carbon:unity)
            tag="$CARBON_TAG"
            if [ -z "$tag" ]; then
                [ "$CHANNEL" = "branch" ] && tag="rustbeta_staging_build" || tag="production_build"
            fi
            for a in Carbon.Linux.Release.tar.gz Carbon.Linux.Debug.tar.gz; do
                echo "https://github.com/CarbonCommunity/Carbon/releases/download/${tag}/${a}"
            done ;;
        oxide:ferrite)
            [ -n "$OXIDE_URL" ] && echo "$OXIDE_URL"
            [ "$CHANNEL" = "branch" ] && echo "https://downloads.oxidemod.com/artifacts/Oxide.Rust/ferrite-staging/Oxide.Rust-linux.zip"
            echo "https://downloads.oxidemod.com/artifacts/Oxide.Rust/ferrite/Oxide.Rust-linux.zip" ;;
        oxide:unity)
            [ -n "$OXIDE_URL" ] && echo "$OXIDE_URL"
            [ "$CHANNEL" = "branch" ] && echo "https://downloads.oxidemod.com/artifacts/Oxide.Rust/staging/Oxide.Rust-linux.zip"
            echo "https://github.com/OxideMod/Oxide.Rust/releases/latest/download/Oxide.Rust-linux.zip" ;;
    esac
}

archive_list() {
    case "$1" in
        *.zip) unzip -Z1 "$2" 2>/dev/null ;;
        *)     tar -tzf "$2" 2>/dev/null ;;
    esac
}

# Prüft, ob das Archiv zur Engine passt, bevor irgendetwas überschrieben wird
archive_ok() {
    local url="$1" file="$2" engine="$3" list
    list="$(archive_list "$url" "$file")" || return 1
    [ -z "$list" ] && return 1
    case "${FRAMEWORK}:${engine}" in
        # alte Ferrite-Builds: eigener Launcher; neuere: preload/Carbon.Ferrite.dll + RustDedicated
        carbon:ferrite) grep -qE '(^|/)RustCarbonDedicated$|(^|/)preload/Carbon\.Ferrite\.dll$' <<<"$list" ;;
        oxide:ferrite)  grep -qE 'Oxide\.Rust\.Bootstrap\.dll$' <<<"$list" ;;
        carbon:unity)   grep -qE '^(\./)?carbon/' <<<"$list" && ! grep -qE '(^|/)RustCarbonDedicated$' <<<"$list" ;;
        oxide:unity)    grep -qE 'RustDedicated_Data/Managed/Oxide' <<<"$list" ;;
    esac
}

install_framework() {
    local engine="$1" force="$2" url tmp="$STATE/fw.download" got="" hash
    [ "$FRAMEWORK" = "vanilla" ] && return 0

    local cur_build; cur_build="$(build_id)"
    local need_dl=0
    # Erstinstallation, Framework-Wechsel, neuer Rust-Build oder Update-Schalter
    if [ "$force" = "1" ] || [ "$(state_get fw_name)" != "${FRAMEWORK}:${engine}" ] \
       || [ "$(state_get fw_build)" != "$cur_build" ] || [ "$FRAMEWORK_UPDATE" = "1" ]; then
        need_dl=1
    fi
    [ "$need_dl" = "0" ] && { log "${FRAMEWORK} ist aktuell (keine Prüfung, Framework Update = 0)."; return 0; }

    while read -r url; do
        [ -z "$url" ] && continue
        [ "$EGG_DEBUG" = "1" ] && log "Versuche ${url}"
        rm -f "$tmp"
        if curl -fsSL --retry 2 -o "$tmp" "$url" && archive_ok "$url" "$tmp" "$engine"; then
            got="$url"; break
        fi
    done < <(framework_urls "$engine")

    if [ -z "$got" ]; then
        if [ -n "$(state_get fw_hash)" ] && [ "$(state_get fw_name)" = "${FRAMEWORK}:${engine}" ] \
           && [ "$(state_get fw_build)" = "$cur_build" ]; then
            warn "Kein passendes ${FRAMEWORK}-Paket für ${engine} erreichbar – installierte Version bleibt."
            return 0
        fi
        err "Kein passendes ${FRAMEWORK}-Paket für ${engine}/${BRANCH} gefunden."
        err "Tipp: Variable 'Carbon-Tag' bzw. 'Oxide-URL' setzen oder Framework auf vanilla stellen."
        return 1
    fi

    hash="$(sha256sum "$tmp" | cut -d' ' -f1)"
    if [ "$force" != "1" ] && [ "$hash" = "$(state_get fw_hash)" ] \
       && [ "$(state_get fw_name)" = "${FRAMEWORK}:${engine}" ] && [ "$(state_get fw_build)" = "$cur_build" ]; then
        log "${FRAMEWORK} ist aktuell."
        rm -f "$tmp"; return 0
    fi

    log "Installiere ${FRAMEWORK} für ${engine} aus ${got}"
    # Launcher eines älteren Carbon-Builds entfernen, wenn das neue Paket keinen mehr hat
    if [ "${FRAMEWORK}:${engine}" = "carbon:ferrite" ] \
       && ! grep -qE '(^|/)RustCarbonDedicated$' <<<"$(archive_list "$got" "$tmp")"; then
        rm -f RustCarbonDedicated
    fi
    case "$got" in
        *.zip) unzip -o -q "$tmp" -d . ;;
        *)     tar -xzf "$tmp" -C . ;;
    esac || { err "Entpacken fehlgeschlagen."; return 1; }
    [ -f RustCarbonDedicated ] && chmod +x RustCarbonDedicated

    state_set fw_hash "$hash"
    state_set fw_name "${FRAMEWORK}:${engine}"
    state_set fw_build "$cur_build"
    rm -f "$tmp"
}

# --------------------------------------------------------------------------- #
#  1) Branch-Wechsel erkennen
# --------------------------------------------------------------------------- #
PREV_BRANCH="$(state_get branch)"
if [ -n "$PREV_BRANCH" ] && [ "$PREV_BRANCH" != "$BRANCH" ]; then
    log "Wechsel von '${PREV_BRANCH}' auf '${BRANCH}'."
    clean_engine_files
fi

# --------------------------------------------------------------------------- #
#  2) Framework-Wechsel weg von Oxide → Spieldateien prüfen (Oxide patcht sie)
# --------------------------------------------------------------------------- #
PREV_FW="$(state_get fw_name)"; PREV_FW="${PREV_FW%%:*}"
FORCE_VALIDATE="$VALIDATE"
if [ "$PREV_FW" = "oxide" ] && [ "$FRAMEWORK" != "oxide" ]; then
    warn "Wechsel weg von Oxide – Spieldateien werden geprüft."
    FORCE_VALIDATE=1
    rm -f "$STATE/fw_hash" "$STATE/fw_name"
fi
[ "$FRAMEWORK" = "vanilla" ] && rm -f "$STATE/fw_hash" "$STATE/fw_name" "$STATE/fw_build"
# Ohne Carbon darf dessen Preload-Datei nicht mitgeladen werden
[ "$FRAMEWORK" != "carbon" ] && rm -f preload/Carbon.Ferrite.dll RustCarbonDedicated

# --------------------------------------------------------------------------- #
#  3) Rust installieren / aktualisieren
# --------------------------------------------------------------------------- #
OLD_BUILD="$(build_id)"
if [ "$(detect_engine)" = "none" ]; then
    steam_update 1 || exit 1
elif [ "$AUTO_UPDATE" = "1" ] || [ "$FORCE_VALIDATE" = "1" ]; then
    steam_update "$FORCE_VALIDATE" || warn "Update fehlgeschlagen – starte mit vorhandenen Dateien."
fi
state_set branch "$BRANCH"
NEW_BUILD="$(build_id)"

ENGINE="$(detect_engine)"
if [ "$ENGINE" = "none" ]; then
    err "Keine Rust-Serverdateien gefunden. Server im Panel neu installieren."
    exit 1
fi
log "Erkannte Engine: ${ENGINE} | Build: ${NEW_BUILD:-unbekannt}"

# Neuer Build oder Validierung überschreibt Oxide-Dateien → neu einspielen
FW_FORCE=0
if [ "$OLD_BUILD" != "$NEW_BUILD" ] || [ "$FORCE_VALIDATE" = "1" ]; then FW_FORCE=1; fi

# --------------------------------------------------------------------------- #
#  4) Framework
# --------------------------------------------------------------------------- #
install_framework "$ENGINE" "$FW_FORCE" || exit 1

# --------------------------------------------------------------------------- #
#  5) Startparameter
# --------------------------------------------------------------------------- #
ARGS=(-batchmode -nographics
      +server.ip 0.0.0.0
      +server.port "${SERVER_PORT:-28015}"
      +server.queryport "${QUERY_PORT:-28017}"
      +server.identity "${SERVER_IDENTITY:-rust}"
      +server.hostname "${HOSTNAME:-Rust Server}"
      +server.description "${DESCRIPTION:-}"
      +server.url "${SERVER_URL:-}"
      +server.headerimage "${SERVER_IMG:-}"
      +server.logoimage "${SERVER_LOGO:-}"
      +server.maxplayers "${MAX_PLAYERS:-50}"
      +server.saveinterval "${SAVEINTERVAL:-300}"
      +rcon.ip 0.0.0.0
      +rcon.port "${RCON_PORT:-28016}"
      +rcon.web 1
      +rcon.password "${RCON_PASS:-}"
      +app.port "${APP_PORT:--1}"
      -logfile "$LOGFILE")

if [ -n "${MAP_URL:-}" ]; then
    ARGS+=(+server.levelurl "$MAP_URL")
else
    ARGS+=(+server.level "${LEVEL:-Procedural Map}" +server.worldsize "${WORLD_SIZE:-3500}" +server.seed "${WORLD_SEED:-12345}")
fi
[ -n "${SERVER_TAGS:-}" ] && ARGS+=(+server.tags "$SERVER_TAGS")

EXTRA=()
if [ -n "${ADDITIONAL_ARGS:-}" ]; then
    if ! eval "EXTRA=( ${ADDITIONAL_ARGS} )" 2>/dev/null; then
        err "Zusätzliche Parameter: Anführungszeichen nicht geschlossen."
        exit 1
    fi
fi

# --------------------------------------------------------------------------- #
#  6) Programm und Umgebung je Engine
# --------------------------------------------------------------------------- #
if [ "$ENGINE" = "ferrite" ]; then
    export LD_LIBRARY_PATH="$PWD/bin:$PWD${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    # Carbon mit eigenem Launcher (ältere Builds) oder über preload/ mit RustDedicated
    if [ "$FRAMEWORK" = "carbon" ] && [ -f RustCarbonDedicated ]; then EXE=./RustCarbonDedicated; else EXE=./RustDedicated; fi
else
    export LD_LIBRARY_PATH="$PWD:$PWD/RustDedicated_Data/Plugins/x86_64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    EXE=./RustDedicated
    if [ "$FRAMEWORK" = "carbon" ] && [ -f carbon/tools/environment.sh ]; then
        # shellcheck disable=SC1091
        source carbon/tools/environment.sh
    fi
fi
[ -x "$EXE" ] || chmod +x "$EXE" 2>/dev/null
[ -x "$EXE" ] || { err "${EXE} fehlt. Server neu installieren."; exit 1; }

if [ "$EGG_DEBUG" = "1" ]; then
    log "Programm: ${EXE}"
    log "LD_LIBRARY_PATH=${LD_LIBRARY_PATH}"
fi

# --------------------------------------------------------------------------- #
#  7) Starten, Log in die Konsole spiegeln, Signale weiterreichen
# --------------------------------------------------------------------------- #
mkdir -p "$(dirname "$LOGFILE")"
: > "$LOGFILE"
STDOUT_LOG="$STATE/stdout.log"
: > "$STDOUT_LOG"

log "Starte ${EXE} …"
# Bash ignoriert SIGINT in Hintergrundprozessen – im Subshell zurücksetzen,
# damit der Server SIGINT bekommt und sauber speichert.
( trap - INT QUIT; exec "$EXE" "${ARGS[@]}" "${EXTRA[@]}" >>"$STDOUT_LOG" 2>&1 ) &
PID=$!

forward() { kill -INT "$PID" 2>/dev/null; }
trap forward INT TERM

# Server-Log spiegeln; RCON-Passwort und Kommandozeile ausfiltern
( tail -n +1 -F --pid="$PID" "$LOGFILE" 2>/dev/null \
    | grep --line-buffered -v -E 'rcon\.password|Command Line:' ) &
TAIL_PID=$!

# Falls die Engine -logfile nicht nutzt: nach 30 s auf stdout ausweichen
(
    sleep 30
    if [ ! -s "$LOGFILE" ] && kill -0 "$PID" 2>/dev/null; then
        echo "${c_warn}[Egg]${c_off} Log-Datei bleibt leer – zeige Programmausgabe."
        tail -n +1 -F --pid="$PID" "$STDOUT_LOG" 2>/dev/null \
            | grep --line-buffered -v -E 'rcon\.password|Command Line:'
    fi
) &
FALLBACK_PID=$!
disown "$TAIL_PID" "$FALLBACK_PID" 2>/dev/null

CODE=0
while kill -0 "$PID" 2>/dev/null; do
    wait "$PID"; CODE=$?   # ein Signal unterbricht wait → erneut warten
done
sleep 1
for p in "$TAIL_PID" "$FALLBACK_PID"; do
    kids="$(pgrep -P "$p" 2>/dev/null)"
    kill "$p" 2>/dev/null
    # shellcheck disable=SC2086
    [ -n "$kids" ] && kill $kids 2>/dev/null
done
log "Server beendet (Code ${CODE})."
exit "$CODE"
