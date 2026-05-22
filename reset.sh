#!/usr/bin/env bash
## ╔══════════════════════════════════════════════════════════════════════╗
## ║  Oracle DB 26ai + ORDS/APEX — Reset Script                         ║
## ║                                                                    ║
## ║  ⚠  WARNING: This destroys ALL data, volumes, and configuration.   ║
## ║  The database will be recreated from scratch on next startup.      ║
## ╚══════════════════════════════════════════════════════════════════════╝

set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly COMPOSE_FILE="${SCRIPT_DIR}/docker-compose.yml"

readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly NC='\033[0m'

info()    { echo -e "${CYAN}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }

readonly VOLUMES=(
    "oracle-db-26ai_data"
    "oracle-db-26ai_ords-config"
    "oracle-db-26ai_ords-logs"
)

confirm_reset() {
    echo ""
    echo -e "${RED}${BOLD}╔══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${RED}${BOLD}║              ⚠  DESTRUCTIVE OPERATION ⚠                 ║${NC}"
    echo -e "${RED}${BOLD}╚══════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo "  This will permanently destroy:"
    echo "    • All Oracle database data (tablespaces, redo logs)"
    echo "    • ORDS configuration and pool settings"
    echo "    • ORDS application logs"
    echo "    • All containers for this project"
    echo ""
    echo -e "  ${BOLD}Your .env file and scripts will NOT be deleted.${NC}"
    echo ""

    if [[ "${1:-}" == "--force" || "${1:-}" == "-f" ]]; then
        warn "Force flag detected — skipping confirmation"
        return 0
    fi

    read -rp "  Type 'RESET' to confirm: " confirmation
    if [[ "${confirmation}" != "RESET" ]]; then
        info "Reset cancelled."
        exit 0
    fi
}

stop_containers() {
    info "Stopping all containers..."
    if docker compose -f "${COMPOSE_FILE}" ps --quiet 2>/dev/null | grep -q .; then
        docker compose -f "${COMPOSE_FILE}" down --timeout 120
        success "Containers stopped and removed"
    else
        success "No running containers found"
    fi
}

remove_volumes() {
    info "Removing Docker volumes..."
    for vol in "${VOLUMES[@]}"; do
        if docker volume inspect "${vol}" &>/dev/null; then
            docker volume rm "${vol}"
            success "Removed volume: ${vol}"
        else
            info "Volume not found (skipped): ${vol}"
        fi
    done
}

clean_orphans() {
    info "Cleaning orphaned resources..."
    local orphans
    orphans=$(docker ps -a --filter "label=com.oracle.project=oracle-db-26ai" --format "{{.ID}}" 2>/dev/null || true)
    if [[ -n "${orphans}" ]]; then
        echo "${orphans}" | xargs docker rm -f 2>/dev/null || true
        success "Removed orphaned containers"
    fi
}

show_summary() {
    echo ""
    echo -e "${GREEN}${BOLD}  Reset Complete${NC}"
    echo ""
    echo "  To start fresh:"
    echo -e "    ${CYAN}./install.sh${NC}           — Full guided setup"
    echo -e "    ${CYAN}docker compose up -d${NC}   — Quick start"
    echo ""
}

main() {
    confirm_reset "${1:-}"
    stop_containers
    remove_volumes
    clean_orphans
    show_summary
}

main "$@"
