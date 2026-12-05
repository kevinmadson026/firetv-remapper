#!/usr/bin/env bash

# Launcher simples: envia o script, encerra instâncias antigas e inicia uma nova.

# IMPORTANTE: altere o IP abaixo sempre que o endereço do Fire TV mudar.

IP="192.168.1.20:5555"



set -euo pipefail



SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

LOCAL_SCRIPT="$SCRIPT_DIR/firetv-remapper.sh"

REMOTE_SCRIPT="/sdcard/firetv-remapper.sh"

REMOTE_LOG="/sdcard/firetv-remapper.log"



if ! command -v adb >/dev/null 2>&1; then

echo "Erro: adb não foi encontrado. Instale o Android Platform Tools e tente novamente." >&2

exit 1

fi

if [[ ! -f "$LOCAL_SCRIPT" ]]; then

echo "Erro: arquivo não encontrado: $LOCAL_SCRIPT" >&2

exit 1

fi



printf 'Dispositivo ADB: %s\n' "$IP"

printf 'Enviando firetv-remapper.sh para %s...\n' "$REMOTE_SCRIPT"

adb connect "$IP"

adb -s "$IP" push "$LOCAL_SCRIPT" "$REMOTE_SCRIPT"



printf 'Encerrando instâncias antigas de firetv-remapper.sh e getevent...\n'

adb -s "$IP" shell 'pkill -9 -f firetv-remapper.sh 2>/dev/null || true; pkill -9 -f getevent 2>/dev/null || true'



printf 'Iniciando remapper em segundo plano; log remoto: %s\n' "$REMOTE_LOG"

adb -s "$IP" shell "nohup sh $REMOTE_SCRIPT > $REMOTE_LOG 2>&1 &"

printf 'Comando enviado. Para acompanhar o log: adb -s %s shell tail -f %s\n' "$IP" "$REMOTE_LOG" tenho esse codigo e quero adicionar a busca automatica pelo ip do firetv: discover_firetv() {

log "${CYAN}Procurando Fire TV na rede ${SUBNET}.0/24 (porta ${PORT})...${NC}"



local found=""

for i in $(seq 1 254); do

ip="${SUBNET}.${i}"

if nc -z -w 1 "$ip" "$PORT" 2>/dev/null; then

found="$ip"

break

fi

done
