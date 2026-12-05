#!/usr/bin/env bash
# Launcher com descoberta automática de Fire TV na rede local.

PORT="5555"
# IP padrão inicial (caso queira tentar direto antes da varredura, ou deixe vazio)
IP_PADRAO="192.168.1.20"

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

if ! command -v nc >/dev/null 2>&1; then
    echo "Erro: o comando 'nc' (netcat) é necessário para a busca automática. Instale-o (ex: sudo apt install netcat)." >&2
    exit 1
fi

# Tenta detectar a sub-rede atual automaticamente (ex: 192.168.1)
get_subnet() {
    local subnet=""
    # Tenta obter pelo ip route ouifconfig
    if command -v ip >/dev/null 2>&1; then
        subnet=$(ip route | grep -oP 'src \K[0-9]+\.[0-9]+\.[0-9]+' | head -n1)
    fi
    if [[ -z "$subnet" ]] && command -v hostname >/dev/null 2>&1; then
        local local_ip
        local_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
        if [[ -n "$local_ip" ]]; then
            subnet=$(echo "$local_ip" | awk -F. '{print $1"."$2"."$3}')
        fi
    fi
    # Fallback se não conseguir detectar
    if [[ -z "$subnet" ]]; then
        subnet="192.168.1"
    fi
    echo "$subnet"
}

discover_firetv() {
    local subnet
    subnet=$(get_subnet)
    echo "Procurando Fire TV na rede ${subnet}.0/24 (porta ${PORT})..." >&2

    local found=""
    for i in $(seq 1 254); do
        local ip="${subnet}.${i}"
        if nc -z -w 1 "$ip" "$PORT" 2>/dev/null; then
            found="$ip"
            break
        fi
    done

    if [ -n "$found" ]; then
        echo "Fire TV encontrado: ${found}" >&2
        echo "${found}:${PORT}"
        return 0
    else
        echo "Nenhum dispositivo com porta ${PORT} encontrado na rede ${subnet}.0/24" >&2
        return 1
    fi
}

# Define o IP: Tenta o padrão configurado ou busca na rede
IP=""
if [[ -n "${IP_PADRAO}" ]] && nc -z -w 1 "${IP_PADRAO}" "${PORT}" 2>/dev/null; then
    IP="${IP_PADRAO}:${PORT}"
    printf 'Fire TV conectado via IP padrão: %s\n' "$IP"
else
    printf 'IP padrão não respondeu. Iniciando varredura automática...\n'
    IP=$(discover_firetv || true)
    if [[ -z "$IP" ]]; then
        echo "Erro: Não foi possível localizar o Fire TV automaticamente na rede." >&2
        exit 1
    fi
fi

printf 'Dispositivo ADB: %s\n' "$IP"
printf 'Enviando firetv-remapper.sh para %s...\n' "$REMOTE_SCRIPT"
adb connect "$IP"
adb -s "$IP" push "$LOCAL_SCRIPT" "$REMOTE_SCRIPT"

printf 'Encerrando instâncias antigas de firetv-remapper.sh e getevent...\n'
adb -s "$IP" shell 'pkill -9 -f firetv-remapper.sh 2>/dev/null || true; pkill -9 -f getevent 2>/dev/null || true'

printf 'Iniciando remapper em segundo plano; log remoto: %s\n' "$REMOTE_LOG"
adb -s "$IP" shell "nohup sh $REMOTE_SCRIPT > $REMOTE_LOG 2>&1 &"
printf 'Comando enviado. Para acompanhar o log: adb -s %s shell tail -f %s\n' "$IP" "$REMOTE_LOG"
