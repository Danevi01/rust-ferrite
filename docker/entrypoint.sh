#!/bin/bash
# Standard-Entrypoint für Pterodactyl-Images
cd /home/container || exit 1

INTERNAL_IP=$(ip route get 1 2>/dev/null | awk '{print $(NF-2);exit}')
export INTERNAL_IP

# {{VARIABLE}} aus dem Startbefehl in ${VARIABLE} umwandeln
MODIFIED_STARTUP=$(echo -e "$(echo -e "${STARTUP}" | sed -e 's/{{/${/g' -e 's/}}/}/g')")
echo "container@pterodactyl~ ${MODIFIED_STARTUP}"

# shellcheck disable=SC2086
eval ${MODIFIED_STARTUP}
