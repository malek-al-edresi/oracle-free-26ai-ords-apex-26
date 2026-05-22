#!/usr/bin/env bash
## ╔══════════════════════════════════════════════════════════════════════╗
## ║  Oracle DB 26ai + ORDS/APEX — Health Check Script                  ║
## ║                                                                    ║
## ║  Validates both Oracle Database and ORDS are healthy and serving.  ║
## ╚══════════════════════════════════════════════════════════════════════╝

set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly COMPOSE_FILE="${SCRIPT_DIR}/docker-compose.yml"

readonly GREEN='\033[0;32m'
readonly RED='\033[0;31m'
readonly YELLOW='\033[1;33m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

info()    { echo -e "${CYAN}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
fail()    { echo -e "${RED}[FAIL]${NC}  $*"; }

EXIT_CODE=0

# Source .env for port variables
[[ -f "${SCRIPT_DIR}/.env" ]] && set -a && source "${SCRIPT_DIR}/.env" && set +a || true

echo ""
echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BOLD}  Health Check — Oracle DB 26ai + ORDS/APEX${NC}"
echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# ─── Container Status ─────────────────────────────────────────────
info "Checking container status..."

DB_STATUS=$(docker inspect --format='{{.State.Health.Status}}' oracle-db-26ai 2>/dev/null || echo "not_found")
ORDS_STATUS=$(docker inspect --format='{{.State.Health.Status}}' ords-26 2>/dev/null || echo "not_found")

case "${DB_STATUS}" in
    healthy)   success "Oracle DB:  healthy" ;;
    starting)  warn    "Oracle DB:  starting (still initializing)" ;;
    unhealthy) fail    "Oracle DB:  unhealthy"; EXIT_CODE=1 ;;
    *)         fail    "Oracle DB:  container not found or not running"; EXIT_CODE=1 ;;
esac

case "${ORDS_STATUS}" in
    healthy)   success "ORDS:       healthy" ;;
    starting)  warn    "ORDS:       starting (waiting for DB or initializing)" ;;
    unhealthy) fail    "ORDS:       unhealthy"; EXIT_CODE=1 ;;
    *)         fail    "ORDS:       container not found or not running"; EXIT_CODE=1 ;;
esac

# ─── ORDS HTTP Check ─────────────────────────────────────────────
ORDS_PORT="${ORDS_HTTP_PORT:-8181}"
info "Testing ORDS HTTP endpoint (localhost:${ORDS_PORT})..."

if curl -fsS --max-time 10 "http://localhost:${ORDS_PORT}/ords/" &>/dev/null; then
    success "ORDS HTTP:  responding on port ${ORDS_PORT}"
else
    fail "ORDS HTTP:  not responding on port ${ORDS_PORT}"
    EXIT_CODE=1
fi

# ─── Oracle Listener Check ───────────────────────────────────────
ORACLE_PORT="${ORACLE_PORT:-1521}"
info "Testing Oracle listener (localhost:${ORACLE_PORT})..."

if timeout 5 bash -c "echo > /dev/tcp/localhost/${ORACLE_PORT}" 2>/dev/null; then
    success "Oracle SQL*Net: listening on port ${ORACLE_PORT}"
else
    fail "Oracle SQL*Net: not listening on port ${ORACLE_PORT}"
    EXIT_CODE=1
fi

# ─── Resource Usage ───────────────────────────────────────────────
echo ""
info "Container resource usage:"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}" \
    oracle-db-26ai ords-26 2>/dev/null || warn "Could not retrieve resource stats"

# ─── Summary ──────────────────────────────────────────────────────
echo ""
if [[ "${EXIT_CODE}" -eq 0 ]]; then
    echo -e "${GREEN}${BOLD}  All checks passed ✓${NC}"
else
    echo -e "${RED}${BOLD}  Some checks failed ✗ — review logs: docker compose logs -f${NC}"
fi
echo ""

exit "${EXIT_CODE}"
