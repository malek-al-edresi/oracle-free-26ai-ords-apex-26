#!/usr/bin/env bash
## ╔══════════════════════════════════════════════════════════════════════╗
## ║  Oracle DB 26ai + ORDS/APEX — Automated Installation Script        ║
## ║                                                                    ║
## ║  This script performs:                                             ║
## ║    1. Prerequisites validation                                     ║
## ║    2. Environment file setup                                       ║
## ║    3. Required directory creation                                  ║
## ║    4. External Docker network creation                             ║
## ║    5. Container build and startup                                  ║
## ║    6. Health verification                                          ║
## ╚══════════════════════════════════════════════════════════════════════╝

set -euo pipefail

# ─── Constants ────────────────────────────────────────────────────
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly COMPOSE_FILE="${SCRIPT_DIR}/docker-compose.yml"
readonly ENV_FILE="${SCRIPT_DIR}/.env"
readonly ENV_EXAMPLE="${SCRIPT_DIR}/.env.example"
readonly NETWORK_NAME="oracle-db_oracle_network"

# ─── Colors ───────────────────────────────────────────────────────
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly CYAN='\033[0;36m'
readonly BOLD='\033[1m'
readonly NC='\033[0m' # No Color

# ─── Helper Functions ─────────────────────────────────────────────
info()    { echo -e "${CYAN}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*" >&2; }
fatal()   { error "$*"; exit 1; }

header() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  $*${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

# ─── Prerequisites Check ─────────────────────────────────────────
check_prerequisites() {
    header "Checking Prerequisites"

    # Docker
    if command -v docker &>/dev/null; then
        local docker_version
        docker_version="$(docker --version 2>/dev/null || echo 'unknown')"
        success "Docker found: ${docker_version}"
    else
        fatal "Docker is not installed. Please install Docker Engine: https://docs.docker.com/engine/install/"
    fi

    # Docker Compose (v2 plugin)
    if docker compose version &>/dev/null; then
        local compose_version
        compose_version="$(docker compose version --short 2>/dev/null || echo 'unknown')"
        success "Docker Compose found: v${compose_version}"
    else
        fatal "Docker Compose v2 plugin not found. Install: https://docs.docker.com/compose/install/"
    fi

    # Docker daemon
    if docker info &>/dev/null; then
        success "Docker daemon is running"
    else
        fatal "Docker daemon is not running. Start it with: sudo systemctl start docker"
    fi

    # Disk space check (minimum 15GB recommended)
    local available_gb
    available_gb=$(df -BG "${SCRIPT_DIR}" | awk 'NR==2 {gsub(/G/,"",$4); print $4}')
    if [[ "${available_gb}" -lt 15 ]]; then
        warn "Low disk space: ${available_gb}GB available (15GB+ recommended)"
    else
        success "Disk space: ${available_gb}GB available"
    fi

    # Memory check (minimum 6GB recommended)
    local total_mem_gb
    total_mem_gb=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo 2>/dev/null || echo "0")
    if [[ "${total_mem_gb}" -lt 6 ]]; then
        warn "Low memory: ${total_mem_gb}GB total (6GB+ recommended)"
    else
        success "System memory: ${total_mem_gb}GB total"
    fi
}

# ─── Environment Setup ───────────────────────────────────────────
setup_environment() {
    header "Setting Up Environment"

    if [[ -f "${ENV_FILE}" ]]; then
        success ".env file already exists"

        # Validate that passwords have been changed from defaults
        if grep -q "changeme" "${ENV_FILE}" 2>/dev/null; then
            warn "Default passwords detected in .env — change them before production use"
        fi
    else
        if [[ -f "${ENV_EXAMPLE}" ]]; then
            cp "${ENV_EXAMPLE}" "${ENV_FILE}"
            success "Created .env from .env.example"
            warn "Edit .env and set secure passwords before continuing"
            warn "  → ORACLE_PWD  (SYS/SYSTEM password)"
            warn "  → ORDS_PWD    (ORDS database user password)"
            echo ""
            read -rp "  Press Enter after editing .env, or Ctrl+C to abort... "
        else
            fatal ".env.example not found. Repository may be incomplete."
        fi
    fi
}

# ─── Directory Structure ─────────────────────────────────────────
create_directories() {
    header "Creating Directory Structure"

    local dirs=(
        "${SCRIPT_DIR}/oracle_startup"
        "${SCRIPT_DIR}/oracle_setup"
        "${SCRIPT_DIR}/apex_installer"
        "${SCRIPT_DIR}/apex_images"
        "${SCRIPT_DIR}/ords_secrets"
        "${SCRIPT_DIR}/ssl"
    )

    for dir in "${dirs[@]}"; do
        if [[ ! -d "${dir}" ]]; then
            mkdir -p "${dir}"
            success "Created: $(basename "${dir}")/"
        else
            success "Exists:  $(basename "${dir}")/"
        fi
    done
}

# ─── Network Setup ────────────────────────────────────────────────
setup_network() {
    header "Setting Up Docker Networks"

    if docker network inspect "${NETWORK_NAME}" &>/dev/null; then
        success "External network '${NETWORK_NAME}' already exists"
    else
        info "Creating external network: ${NETWORK_NAME}"
        docker network create "${NETWORK_NAME}"
        success "Created network: ${NETWORK_NAME}"
    fi
}

# ─── Oracle Container Registry Reminder ──────────────────────────
check_registry_access() {
    header "Oracle Container Registry"

    info "This project uses images from container-registry.oracle.com"
    info "You must accept the license agreement before pulling images."
    echo ""
    info "  1. Visit: https://container-registry.oracle.com"
    info "  2. Sign in with your Oracle Account (free)"
    info "  3. Navigate to 'database/free' and accept the license"
    info "  4. Navigate to 'database/ords' and accept the license"
    info "  5. Run: docker login container-registry.oracle.com"
    echo ""

    # Test registry access
    if docker pull --quiet container-registry.oracle.com/database/free:latest &>/dev/null 2>&1; then
        success "Registry access verified (database/free)"
    else
        warn "Cannot pull database/free image — ensure you have logged in:"
        warn "  docker login container-registry.oracle.com"
    fi
}

# ─── Start Services ──────────────────────────────────────────────
start_services() {
    header "Starting Services"

    info "Pulling latest images (this may take several minutes on first run)..."
    docker compose -f "${COMPOSE_FILE}" pull

    info "Starting containers in detached mode..."
    docker compose -f "${COMPOSE_FILE}" up -d

    success "Containers started successfully"
    echo ""
    info "Oracle Database will take 5-15 minutes to initialize on first run."
    info "ORDS will start automatically once the database is healthy."
}

# ─── Post-Install Status ─────────────────────────────────────────
show_status() {
    header "Installation Summary"

    echo ""
    echo -e "  ${BOLD}Container Status:${NC}"
    docker compose -f "${COMPOSE_FILE}" ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}" 2>/dev/null || \
        docker compose -f "${COMPOSE_FILE}" ps
    echo ""

    echo -e "  ${BOLD}Access Points:${NC}"
    echo -e "    Oracle DB :  localhost:${ORACLE_PORT:-1521}"
    echo -e "    ORDS HTTP :  http://localhost:${ORDS_HTTP_PORT:-8181}/ords/"
    echo -e "    APEX      :  http://localhost:${ORDS_HTTP_PORT:-8181}/ords/apex"
    echo ""

    echo -e "  ${BOLD}Useful Commands:${NC}"
    echo -e "    Logs (all)    :  docker compose logs -f"
    echo -e "    Logs (DB)     :  docker compose logs -f oracle-db"
    echo -e "    Logs (ORDS)   :  docker compose logs -f ords"
    echo -e "    Health check  :  ./healthcheck.sh"
    echo -e "    Stop          :  docker compose down"
    echo -e "    Reset         :  ./reset.sh"
    echo ""

    success "Installation complete. Monitor progress with: docker compose logs -f"
}

# ─── Main ─────────────────────────────────────────────────────────
main() {
    header "Oracle Database Free 26ai + ORDS/APEX Installer"

    # Source .env if it exists (for port variables in status)
    [[ -f "${ENV_FILE}" ]] && set -a && source "${ENV_FILE}" && set +a || true

    check_prerequisites
    setup_environment
    create_directories
    setup_network
    check_registry_access
    start_services

    # Re-source .env for updated values
    [[ -f "${ENV_FILE}" ]] && set -a && source "${ENV_FILE}" && set +a || true

    show_status
}

main "$@"
