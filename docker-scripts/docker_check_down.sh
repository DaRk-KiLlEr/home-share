#!/bin/bash

# ==================================================
# CONFIGURACAO
# ==================================================

SSH_USER="root"
SSH_PASS="SUBSTITUIR_PELA_PASSWORD_ATUAL"

DELAY=5
MIN_STOPPED_MINUTES=1

LXC_LIST=(
    "192.168.1.12|host1"
    "192.168.1.13|host2"
    "192.168.1.14|host3"
    "192.168.1.14|host4"
)

# ==================================================
# VALIDACAO
# ==================================================

if ! command -v sshpass >/dev/null 2>&1; then
    echo "[ERRO] sshpass não está instalado."
    exit 1
fi

if ! [[ "$MIN_STOPPED_MINUTES" =~ ^[0-9]+$ ]]; then
    echo "[ERRO] MIN_STOPPED_MINUTES inválido."
    exit 1
fi

# ==================================================
# INICIO
# ==================================================

START_TIME=$SECONDS

TOTAL=${#LXC_LIST[@]}
CHECKED=0
SKIPPED=0
UNAVAILABLE=0
STARTED=0
ERRORS=0

echo "=================================================="
echo "          DOCKER CONTAINER RECOVERY"
echo "          Data: $(date '+%d/%m/%Y %H:%M:%S')"
echo "=================================================="
echo

# ==================================================
# PROCESSAMENTO DOS LXCS
# ==================================================

for ENTRY in "${LXC_LIST[@]}"; do

    IP="${ENTRY%%|*}"
    HOST="${ENTRY##*|}"

    echo "------ $IP [$HOST] ------"

    OUTPUT=$(sshpass -p "$SSH_PASS" ssh \
        -o ConnectTimeout=8 \
        -o StrictHostKeyChecking=accept-new \
        -o LogLevel=ERROR \
        "$SSH_USER@$IP" \
        "bash -s -- $MIN_STOPPED_MINUTES" 2>&1 <<'REMOTE'

MINUTES="$1"

# --------------------------------------------------
# DETECTAR SESSOES SSH ROOT
# --------------------------------------------------

if ! command -v loginctl >/dev/null 2>&1; then
    echo "[ERRO] loginctl indisponível."
    exit 20
fi

SESSIONS=$(loginctl list-sessions --no-legend 2>/dev/null)

if [ $? -ne 0 ]; then
    echo "[ERRO] Não foi possível consultar sessões."
    exit 20
fi

SSH_COUNT=0

while read -r SESSION_ID SESSION_UID SESSION_USER SEAT LEADER CLASS TTY REST; do

    [ -z "$SESSION_ID" ] && continue
    [ "$SESSION_UID" != "0" ] && continue

    INFO=$(loginctl show-session "$SESSION_ID" \
        -p User -p Service -p Remote -p Class 2>/dev/null)

    if echo "$INFO" | grep -qx 'User=0' &&
       echo "$INFO" | grep -qx 'Service=sshd' &&
       echo "$INFO" | grep -qx 'Remote=yes' &&
       echo "$INFO" | grep -qx 'Class=user'; then

        SSH_COUNT=$((SSH_COUNT + 1))
    fi

done <<< "$SESSIONS"

if [ "$SSH_COUNT" -eq 0 ]; then
    echo "[ERRO] Nenhuma sessão SSH root identificada."
    exit 20
fi

if [ "$SSH_COUNT" -gt 1 ]; then
    echo "[SKIP] Outra sessão SSH root ativa ($SSH_COUNT sessões)."
    exit 10
fi

# --------------------------------------------------
# VERIFICAR DOCKER
# --------------------------------------------------

if ! docker info >/dev/null 2>&1; then
    echo "[ERRO] Docker indisponível."
    exit 20
fi

# --------------------------------------------------
# VERIFICAR CONTAINERS PARADOS
# --------------------------------------------------

NOW=$(date +%s)
MIN_AGE=$((MINUTES * 60))
COUNT=0
HAD_ERROR=0

CONTAINERS=$(docker ps -aq --filter status=exited)

if [ -z "$CONTAINERS" ]; then
    echo "[OK] Sem containers parados."
    exit 0
fi

for C in $CONTAINERS; do

    NAME=$(docker inspect -f '{{.Name}}' "$C" 2>/dev/null)
    NAME=${NAME#/}

    FINISHED=$(docker inspect -f '{{.State.FinishedAt}}' "$C" 2>/dev/null)
    FINISHED_TS=$(date -d "$FINISHED" +%s 2>/dev/null)

    if [ -z "$FINISHED_TS" ]; then
        echo "[ERRO] $NAME - Não foi possível verificar a data."
        HAD_ERROR=1
        continue
    fi

    AGE=$((NOW - FINISHED_TS))

    if [ "$AGE" -lt "$MIN_AGE" ]; then
        echo "[SKIP] $NAME - Parado há menos de $MINUTES minutos."
        continue
    fi

    if docker start "$C" >/dev/null 2>&1; then
        echo "[START] $NAME iniciado."
        COUNT=$((COUNT + 1))
    else
        echo "[ERRO] $NAME - Falha ao iniciar."
        HAD_ERROR=1
    fi

done

# --------------------------------------------------
# RESUMO DO LXC
# --------------------------------------------------

if [ "$COUNT" -gt 0 ]; then
    echo "[RESUMO] Foram iniciados $COUNT containers."
else
    echo "[OK] Nenhum container elegível para iniciar."
fi

if [ "$HAD_ERROR" -ne 0 ]; then
    exit 20
fi

exit 0

REMOTE
    )

    RC=$?

    if [ -n "$OUTPUT" ]; then
        printf '%s\n' "$OUTPUT"
    fi

    case "$RC" in
        0)
            CHECKED=$((CHECKED + 1))
            ;;
        10)
            SKIPPED=$((SKIPPED + 1))
            ;;
        255)
            UNAVAILABLE=$((UNAVAILABLE + 1))
            echo "[ERRO] SSH indisponível ou LXC parado."
            ;;
        *)
            ERRORS=$((ERRORS + 1))
            ;;
    esac

    LINE_STARTED=$(printf '%s\n' "$OUTPUT" | grep -c '^\[START\]' || true)
    STARTED=$((STARTED + LINE_STARTED))

    LINE_ERRORS=$(printf '%s\n' "$OUTPUT" | grep -c '^\[ERRO\]' || true)
    if [ "$RC" -ne 255 ]; then
        ERRORS=$((ERRORS + LINE_ERRORS))
        if [ "$RC" -eq 20 ] && [ "$LINE_ERRORS" -gt 0 ]; then
            ERRORS=$((ERRORS - 1))
        fi
    fi

    if [ "$IP" != "${LXC_LIST[-1]%%|*}" ]; then
        sleep "$DELAY"
    fi

    echo

done

# ==================================================
# RESUMO FINAL
# ==================================================

DURATION=$((SECONDS - START_TIME))

echo "=================================================="
echo "                 RESUMO FINAL"
echo "=================================================="
echo "LXCs na lista:          $TOTAL"
echo "LXCs consultados:       $CHECKED"
echo "LXCs ignorados:         $SKIPPED"
echo "LXCs indisponíveis:     $UNAVAILABLE"
echo "Containers iniciados:   $STARTED"
echo "Erros:                  $ERRORS"
echo "Duração:                ${DURATION}s"
echo "=================================================="
echo "             EXECUÇÃO CONCLUÍDA"
echo "=================================================="
