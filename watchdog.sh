#!/data/data/com.termux/files/usr/bin/bash

# ================= CONFIGURAÇÕES =================
SUBNET="192.168.1"
PORT="5555"
CHECK_INTERVAL=10
RESET_INTERVAL=300 # 600 segundos = 10 minutos exatos
# =================================================

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

DEVICE=""
LAST_IP=""
MONITORED_EVENT=""
LAST_RESET_TIME=$(date +%s)

log() {
    echo -e "$(date '+%H:%M:%S') $1"
}

discover_firetv() {
    log "${CYAN}Procurando Fire TV na rede ${SUBNET}.0/24 (porta ${PORT})...${NC}"

    local found=""
    for i in $(seq 1 254); do
        ip="${SUBNET}.${i}"
        if nc -z -w 1 "$ip" "$PORT" 2>/dev/null; then
            found="$ip"
            break
        fi
    done

    if [ -n "$found" ]; then
        log "${GREEN}Fire TV encontrado: ${found}${NC}"
        DEVICE="${found}:${PORT}"
        LAST_IP="$found"
        return 0
    else
        log "${RED}Nenhum dispositivo com porta ${PORT} encontrado${NC}"
        DEVICE=""
        return 1
    fi
}

check_connection() {
    if [ -z "$DEVICE" ]; then
        return 1
    fi
    adb connect "$DEVICE" >/dev/null 2>&1
    adb -s "$DEVICE" get-state 2>/dev/null | grep -q "device"
}

find_remote_event() {
    local target=""
    for dev in $(adb -s "$DEVICE" shell "ls /dev/input/event*" 2>/dev/null); do
        local info
        info=$(adb -s "$DEVICE" shell "getevent -i $dev" 2>/dev/null)
        if echo "$info" | grep -Eiq "amazon|remote|gpio-keys|kpd|mtk-kpd"; then
            if echo "$info" | grep -q "0001 "; then
                target="$dev"
                break
            fi
        fi
    done
    echo "$target" | tr -d '\r'
}

is_running() {
    # 1. Verifica se o processo getevent está ativo
    local process_info
    process_info=$(adb -s "$DEVICE" shell "pgrep -f getevent" 2>/dev/null)
    
    if [ -z "$process_info" ]; then
        log "${YELLOW}Processo getevent não está rodando.${NC}"
        return 1
    fi

    # 2. Descobre o evento atual do controle
    local current_event
    current_event=$(find_remote_event)

    if [ -z "$current_event" ]; then
        return 0 
    fi

    if [ -z "$MONITORED_EVENT" ]; then
        MONITORED_EVENT="$current_event"
        return 0
    fi

    # 3. Se o evento do controle mudou, força sincronização
    if [ "$current_event" != "$MONITORED_EVENT" ]; then
        log "${YELLOW}Mudança de hardware detectada: $MONITORED_EVENT para $current_event.${NC}"
        MONITORED_EVENT="$current_event"
        return 1
    fi

    return 0
}

restart_remapper() {
    log "${YELLOW}Reinicializando remapper e limpando processos antigos...${NC}"

    # Mata os processos usando apenas comandos padrão do shell (sem precisar de su)
    adb -s "$DEVICE" shell "pkill -9 -f getevent; pkill -9 -f firetv-remapper; killall -9 getevent" >/dev/null 2>&1
    sleep 1

    # Inicia uma única instância limpa em segundo plano
    adb -s "$DEVICE" shell "nohup sh /sdcard/firetv-remapper.sh > /sdcard/firetv-remapper.log 2>&1 &"
    sleep 3

    if adb -s "$DEVICE" shell "pgrep -f getevent" >/dev/null 2>&1; then
        log "${GREEN}Remapper reiniciado e sincronizado com sucesso${NC}"
        LAST_RESET_TIME=$(date +%s)
        return 0
    else
        log "${RED}Falha ao iniciar o remapper. Tentando novamente no próximo ciclo...${NC}"
        return 1
    fi
}

# ================= INÍCIO =================

log "Watchdog inteligente iniciado"
echo "----------------------------------------"

while ! discover_firetv; do
    log "Tentando novamente em 15 segundos..."
    sleep 15
done

log "Usando dispositivo: $DEVICE"

# Limpeza inicial sem root
log "${CYAN}Limpando processos anteriores no dispositivo...${NC}"
adb -s "$DEVICE" shell "pkill -9 -f getevent; pkill -9 -f firetv-remapper; killall -9 getevent" >/dev/null 2>&1
sleep 1

log "Verificando a cada ${CHECK_INTERVAL}s | Reset preventivo a cada $((RESET_INTERVAL / 60))min"
echo "----------------------------------------"

# ================= LOOP PRINCIPAL =================
while true; do
    if ! check_connection; then
        log "${RED}Conexão perdida. Tentando reconectar...${NC}"
        adb disconnect >/dev/null 2>&1

        if [ -n "$LAST_IP" ]; then
            DEVICE="${LAST_IP}:${PORT}"
            if check_connection; then
                log "${GREEN}Reconectado no IP anterior (${LAST_IP})${NC}"
            else
                discover_firetv || { sleep 10; continue; }
            fi
        else
            discover_firetv || { sleep 10; continue; }
        fi
    fi

    current_time=$(date +%s)
    elapsed_time=$((current_time - LAST_RESET_TIME))

    if [ "$elapsed_time" -ge "$RESET_INTERVAL" ]; then
        log "${CYAN}Tempo limite atingido (10 min). Executando limpeza preventiva...${NC}"
        restart_remapper
    elif is_running; then
        log "${GREEN}OK - rodando e sincronizado (${MONITORED_EVENT:-geral}) [${elapsed_time}s/${RESET_INTERVAL}s]${NC}"
    else
        restart_remapper
    fi

    sleep $CHECK_INTERVAL
done
