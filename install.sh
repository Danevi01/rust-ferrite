#!/bin/bash
# =============================================================================
#  Rust Ferrite Egg – Installation (läuft einmalig im Installer-Container)
#  Lädt SteamCMD und Rust für den gewählten Kanal. Framework (Oxide/Carbon)
#  wird beim ersten Start installiert.
# =============================================================================
set -uo pipefail

apt-get update -qq
apt-get install -y -qq --no-install-recommends curl ca-certificates tar lib32gcc-s1 >/dev/null

mkdir -p /mnt/server
cd /mnt/server || exit 1
export HOME=/mnt/server

APPID=258550
CHANNEL="${RUST_CHANNEL:-live}"
case "$CHANNEL" in
    branch) BRANCH="${BRANCH_BRANCH:-new-engine-staging}" ;;
    *)      BRANCH="${LIVE_BRANCH:-new-engine}" ;;
esac
[ -z "$BRANCH" ] && BRANCH="public"
echo "[Install] Kanal ${CHANNEL} → Steam-Branch ${BRANCH}"

mkdir -p .rustegg logs

# Bei einer Neuinstallation auf anderem Branch alte Engine-Dateien entfernen
PREV="$(cat .rustegg/branch 2>/dev/null || true)"
if [ -n "$PREV" ] && [ "$PREV" != "$BRANCH" ]; then
    echo "[Install] Branch-Wechsel ${PREV} → ${BRANCH}: entferne alte Engine-Dateien"
    rm -rf RustDedicated RustDedicated_Data RustCarbonDedicated bin UnityPlayer.so \
           steamapps/appmanifest_${APPID}.acf carbon/managed carbon/ferrite carbon/native carbon/tools oxide/.oxide
    find . -maxdepth 1 -type f -name '*.so' -delete
    rm -f .rustegg/fw_hash .rustegg/fw_name .rustegg/fw_build
fi

if [ ! -x steamcmd/steamcmd.sh ]; then
    mkdir -p steamcmd
    curl -fsSL https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz | tar -xz -C steamcmd
fi

ARGS=(+force_install_dir /mnt/server +login anonymous +app_update "$APPID")
[ "$BRANCH" != "public" ] && ARGS+=(-beta "$BRANCH")
ARGS+=(validate +quit)

OK=0
for attempt in 1 2 3 4; do
    echo "[Install] SteamCMD Versuch ${attempt}/4"
    ./steamcmd/steamcmd.sh "${ARGS[@]}" 2>&1 | tee /tmp/steam.log
    if grep -q "Success! App '${APPID}'" /tmp/steam.log; then
        OK=1; break
    fi
    sleep 3
done

if [ "$OK" != "1" ]; then
    echo "[Install] FEHLER: Rust konnte nicht geladen werden (Branch '${BRANCH}' prüfen)."
    tail -n 30 /tmp/steam.log
    exit 1
fi

mkdir -p .steam/sdk32 .steam/sdk64
cp -f steamcmd/linux32/steamclient.so .steam/sdk32/ 2>/dev/null || true
cp -f steamcmd/linux64/steamclient.so .steam/sdk64/ 2>/dev/null || true

printf '%s' "$BRANCH" > .rustegg/branch

if [ -f bin/Assembly-CSharp.dll ] || [ -d bin/linux-x64 ]; then
    echo "[Install] Fertig – neue Engine (Ferrite) erkannt."
elif [ -d RustDedicated_Data ]; then
    echo "[Install] Fertig – Unity-Version erkannt."
else
    echo "[Install] Warnung: Engine nicht erkannt."
fi
