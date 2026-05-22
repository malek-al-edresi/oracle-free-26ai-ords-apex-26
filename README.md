# Oracle Database Free 26ai + ORDS + APEX — Docker Stack

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Docker Compose](https://img.shields.io/badge/Docker_Compose-v2-2496ED?logo=docker)](docker-compose.yml)
[![Oracle Database](https://img.shields.io/badge/Oracle_DB-26ai_Free-F80000?logo=oracle)](https://www.oracle.com/database/free/)
[![ORDS](https://img.shields.io/badge/ORDS-26.x-F80000?logo=oracle)](https://www.oracle.com/database/technologies/appdev/rest.html)

Production-grade Docker Compose stack for **Oracle Database Free 26ai** with **Oracle REST Data Services (ORDS)** and **Oracle APEX**.

One command to start. Zero manual configuration.

<p align="center">
  <img src="screenshot/apex_running.png" alt="Oracle APEX Login — Running on localhost:8181" width="900"/>
</p>

---

## Features

- **Oracle Database Free 26ai** — Latest AI-enabled Oracle database (free edition)
- **ORDS 26.x** — REST API gateway and APEX web server
- **Oracle APEX** — Low-code application development platform
- **One-command startup** — `./install.sh` handles everything
- **Production-grade** — Resource limits, health checks, log rotation, graceful shutdown
- **Persistent storage** — Docker named volumes for data durability
- **Network isolation** — Internal bridge network with optional shared network
- **SSL-ready** — HTTPS port pre-configured, bring your own certificates

## Architecture

```
┌──────────────────────────────────────────────────────────┐
│                    Docker Host                           │
│                                                          │
│  ┌─────────────────┐     ┌─────────────────────────┐    │
│  │  Oracle DB 26ai  │────▶│  ORDS 26 + APEX         │    │
│  │  :1521           │     │  :8181 (HTTP)            │    │
│  │                  │     │  :8443 (HTTPS)           │    │
│  └────────┬─────────┘     └────────┬────────────────┘    │
│           │                        │                     │
│  ┌────────▼─────────┐     ┌────────▼────────────────┐    │
│  │  oracle_data      │     │  ords_config             │    │
│  │  (Named Volume)   │     │  ords_logs               │    │
│  └──────────────────┘     └─────────────────────────┘    │
│                                                          │
│  Networks: oracle_internal (bridge)                      │
│            oracle_shared   (external)                    │
└──────────────────────────────────────────────────────────┘
```

## Prerequisites

| Requirement | Minimum | Recommended |
|---|---|---|
| Docker Engine | 20.10+ | Latest |
| Docker Compose | v2.0+ | Latest |
| RAM | 6 GB | 8+ GB |
| Disk | 15 GB | 30+ GB |
| OS | Linux (amd64) | Ubuntu 22.04+ / RHEL 8+ |

> **Note:** Oracle Database Free images are `linux/amd64` only. On Apple Silicon (M1/M2/M3), Docker will use Rosetta emulation.

### Oracle Container Registry

You must accept the Oracle license and authenticate before pulling images:

1. Visit [container-registry.oracle.com](https://container-registry.oracle.com)
2. Sign in with your Oracle Account (free to create)
3. Navigate to **database/free** → Accept the license agreement
4. Navigate to **database/ords** → Accept the license agreement
5. Authenticate Docker:

```bash
docker login container-registry.oracle.com
```

## Quick Start

```bash
# 1. Clone the repository
git clone https://github.com/malek-al-edresi/oracle-free-26ai-ords-apex-26.git
cd oracle-free-26ai-ords-apex-26

# 2. Run the installer (handles everything)
chmod +x install.sh healthcheck.sh reset.sh
./install.sh

# 3. Monitor startup progress
docker compose logs -f
```

Or manually:

```bash
# Copy and edit environment config
cp .env.example .env
nano .env  # Set ORACLE_PWD and ORDS_PWD

# Create the external network
docker network create oracle-db_oracle_network

# Start the stack
docker compose up -d

# Watch logs
docker compose logs -f
```

## Access Points

| Service | URL | Default Port |
|---|---|---|
| **Oracle DB** | `localhost:1521` (SQL*Net) | 1521 |
| **ORDS** | `http://localhost:8181/ords/` | 8181 |
| **APEX** | `http://localhost:8181/ords/apex` | 8181 |
| **HTTPS** | `https://localhost:8443/ords/` | 8443 |

### Default APEX Login

| Field | Value |
|---|---|
| Workspace | `INTERNAL` |
| Username | `ADMIN` |
| Password | *(set during APEX install)* |

## APEX Installation

APEX is installed automatically by the ORDS container when it detects the APEX installer files in `/opt/oracle/apex`.

1. Download APEX from [oracle.com/apex/download](https://www.oracle.com/tools/downloads/apex-downloads.html)
2. Extract the zip into `./apex_installer/`
3. The directory structure should be:

```
apex_installer/
├── apex/
│   ├── apexins.sql
│   ├── apex_rest_config.sql
│   ├── images/
│   └── ...
└── apex_26.1.zip  (optional, can be removed after extraction)
```

4. Start the stack — ORDS will install APEX automatically.

See [docs/apex-install.md](docs/apex-install.md) for detailed instructions.

## Configuration

All configuration is done via the `.env` file. See [.env.example](.env.example) for all available options.

| Variable | Default | Description |
|---|---|---|
| `ORACLE_PWD` | *(required)* | SYS/SYSTEM password |
| `ORDS_PWD` | *(required)* | ORDS database user password |
| `ORACLE_PDB` | `FREEPDB1` | Pluggable database name |
| `ORACLE_PORT` | `1521` | Host port for Oracle listener |
| `ORDS_HTTP_PORT` | `8181` | Host port for ORDS HTTP |
| `ORDS_HTTPS_PORT` | `8443` | Host port for ORDS HTTPS |
| `ORACLE_SHM_SIZE` | `2g` | Shared memory for SGA/PGA |
| `ORACLE_MEM_LIMIT` | `4g` | DB container memory limit |
| `ORDS_MEM_LIMIT` | `2g` | ORDS container memory limit |
| `ORDS_JVM_XMS` | `512m` | ORDS JVM initial heap |
| `ORDS_JVM_XMX` | `1g` | ORDS JVM max heap |

## Project Structure

```
.
├── docker-compose.yml     # Service definitions (source of truth)
├── .env.example           # Environment variable template
├── .env                   # Your local config (git-ignored)
├── install.sh             # Automated setup script
├── reset.sh               # Full teardown and cleanup
├── healthcheck.sh         # Service health validation
├── oracle_startup/        # Scripts run on every DB startup
├── oracle_setup/          # Scripts run on first DB creation only
├── apex_installer/        # APEX installation files
├── apex_images/           # APEX static image assets
├── ords_secrets/          # ORDS credential files
├── ssl/                   # TLS certificates for HTTPS
├── docs/                  # Documentation
│   ├── installation.md
│   ├── apex-install.md
│   ├── troubleshooting.md
│   └── architecture.md
└── LICENSE
```

## Useful Commands

```bash
# Start / Stop
docker compose up -d
docker compose down

# View logs
docker compose logs -f
docker compose logs -f oracle-db
docker compose logs -f ords

# Health check
./healthcheck.sh

# Connect to Oracle via SQL*Plus
docker exec -it oracle-db-26ai sqlplus sys/YOUR_PASSWORD@FREEPDB1 as sysdba

# Reset everything (destroys data)
./reset.sh

# Restart a single service
docker compose restart ords
```

## Volumes and Persistence

| Volume | Mount Point | Purpose |
|---|---|---|
| `oracle-db-26ai_data` | `/opt/oracle/oradata` | Database files, redo logs, control files |
| `oracle-db-26ai_ords-config` | `/etc/ords/config` | ORDS pool configuration |
| `oracle-db-26ai_ords-logs` | `/tmp/ords` | ORDS application logs |

Data persists across `docker compose down` and `docker compose up`. Only `./reset.sh` destroys volumes.

## Security Notes

- **Change default passwords** in `.env` before first run
- `.env` is git-ignored — never commit secrets
- All bind mounts are read-only (`:ro`) where possible
- Oracle listener is exposed on the host — use firewall rules in production
- For HTTPS, place valid TLS certificates in `./ssl/`
- Consider using Docker secrets for production deployments

## Documentation

- [Installation Guide](docs/installation.md)
- [APEX Installation](docs/apex-install.md)
- [Architecture](docs/architecture.md)
- [Troubleshooting](docs/troubleshooting.md)

## Troubleshooting

See [docs/troubleshooting.md](docs/troubleshooting.md) for solutions to common issues including:

- ORDS "App Unavailable" errors
- `ORDS_PUBLIC_USER` account locked
- Port conflicts
- APEX static images not loading
- `ORA-01017: invalid username/password`
- Health check delays on first startup

## Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/improvement`)
3. Commit your changes (`git commit -am 'Add improvement'`)
4. Push to the branch (`git push origin feature/improvement`)
5. Open a Pull Request

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE) for details.

> **Disclaimer:** Oracle Database, ORDS, and APEX are products of Oracle Corporation. This project provides a Docker Compose configuration for development and testing purposes. Ensure compliance with Oracle's licensing terms for your use case.

---

**Maintainer:** [@malek-al-edresi](https://github.com/malek-al-edresi)
