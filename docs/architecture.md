# Architecture

Technical architecture documentation for the Oracle Database Free 26ai + ORDS + APEX Docker stack.

---

## Table of Contents

1. [System Overview](#system-overview)
2. [Container Architecture](#container-architecture)
3. [Network Architecture](#network-architecture)
4. [Volume Architecture](#volume-architecture)
5. [Startup Sequence](#startup-sequence)
6. [Health Check Strategy](#health-check-strategy)
7. [Resource Management](#resource-management)
8. [Security Model](#security-model)

---

## System Overview

This stack runs two Docker containers that together provide a complete Oracle development platform:

```
┌─────────────────────────────────────────────────────────────────────┐
│                         Docker Host                                 │
│                                                                     │
│  ┌──────────────────────────┐   ┌──────────────────────────────┐   │
│  │    oracle-db-26ai         │   │         ords-26               │   │
│  │                          │   │                              │   │
│  │  Oracle Database Free    │   │  ORDS 26.x (Jetty)          │   │
│  │  26ai                    │   │  + APEX Runtime              │   │
│  │                          │   │                              │   │
│  │  Listener: 1521          │◄──│  HTTP:  8080 → host:8181     │   │
│  │  PDB: FREEPDB1           │   │  HTTPS: 8443 → host:8443    │   │
│  │  CDB: FREE               │   │                              │   │
│  │                          │   │  JVM: 512m–1g heap           │   │
│  │  SHM: 2GB                │   │                              │   │
│  │  Mem Limit: 4GB          │   │  Mem Limit: 2GB              │   │
│  └────────┬─────────────────┘   └──────┬───────────────────────┘   │
│           │                            │                           │
│  ┌────────▼──────────┐        ┌────────▼────────────────────┐     │
│  │  oracle_data       │        │  ords_config                │     │
│  │  (named volume)    │        │  ords_logs                  │     │
│  │                    │        │  (named volumes)             │     │
│  │  /opt/oracle/      │        │  /etc/ords/config/           │     │
│  │   oradata/         │        │  /tmp/ords/                  │     │
│  └───────────────────┘        └─────────────────────────────┘     │
│                                                                     │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Bind Mounts (read-only)                                    │   │
│  │  ./oracle_startup  → /opt/oracle/scripts/startup            │   │
│  │  ./oracle_setup    → /opt/oracle/scripts/setup              │   │
│  │  ./apex_installer  → /opt/oracle/apex                       │   │
│  │  ./ords_secrets    → /opt/oracle/variables                  │   │
│  │  ./ssl             → /opt/oracle/ssl                        │   │
│  └─────────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────┘
```

---

## Container Architecture

### Oracle Database (`oracle-db`)

| Property | Value |
|---|---|
| Image | `container-registry.oracle.com/database/free:latest` |
| Container Name | `oracle-db-26ai` |
| Internal Hostname | `oracle-db` |
| Platform | `linux/amd64` |
| Exposed Port | `1521` (SQL*Net) |
| Restart Policy | `unless-stopped` |
| SHM Size | 2 GB (configurable) |
| Stop Grace Period | 2 minutes |

**Oracle Database Free 26ai Limits:**
- Maximum 2 CPU threads
- Maximum 2 GB SGA+PGA
- Maximum 12 GB user data
- Single CDB with one PDB

**Initialization Scripts:**

| Mount | Container Path | Execution |
|---|---|---|
| `./oracle_setup/` | `/opt/oracle/scripts/setup/` | **Once** — on first database creation only |
| `./oracle_startup/` | `/opt/oracle/scripts/startup/` | **Every** database startup |

Scripts are executed in alphabetical order. Use numeric prefixes (e.g., `01_create_users.sql`, `02_grants.sql`) to control order.

### ORDS (`ords`)

| Property | Value |
|---|---|
| Image | `container-registry.oracle.com/database/ords:latest` |
| Container Name | `ords-26` |
| Platform | `linux/amd64` |
| HTTP Port | 8080 (mapped to host 8181) |
| HTTPS Port | 8443 |
| Restart Policy | `unless-stopped` |
| Stop Grace Period | 30 seconds |
| Server | Embedded Jetty (standalone mode) |

**ORDS runs in standalone mode** using the embedded Jetty server. The command `serve --port 8080` starts ORDS without requiring an external application server (Tomcat, WebLogic, etc.). This is Oracle's recommended deployment for containerized environments.

**ORDS Environment Variables:**

| Variable | Purpose |
|---|---|
| `DBHOST` | Database hostname (resolves via Docker DNS → `oracle-db`) |
| `DBPORT` | Database listener port |
| `DBSERVICENAME` | PDB service name for the connection pool |
| `ORACLE_PWD` | SYS password for database administration |
| `ORDS_PWD` | ORDS schema user password |
| `_JAVA_OPTIONS` | JVM heap configuration (Xms/Xmx) |

---

## Network Architecture

### Internal Network (`oracle_internal`)

```
oracle-db ◄──── bridge ────► ords
   :1521                     :8080
```

- **Type:** Docker bridge network
- **Purpose:** Isolates database ↔ ORDS traffic from the host network
- **DNS:** Docker's embedded DNS resolves container hostnames automatically
- ORDS connects to `oracle-db:1521` — no host IP needed

### Shared Network (`oracle_shared`)

```
oracle-db ◄──── external ────► ords
                    │
                    ▼
            Other projects
         (JasperReports, APIs, etc.)
```

- **Type:** External network (must be created before `docker compose up`)
- **Name:** `oracle-db_oracle_network`
- **Purpose:** Allows other Docker Compose projects to connect to the database
- **Creation:** `docker network create oracle-db_oracle_network`

**Cross-project connection example:**

```yaml
# In another project's docker-compose.yml
services:
  my-app:
    networks:
      - oracle_net
networks:
  oracle_net:
    external: true
    name: oracle-db_oracle_network
```

The app can then connect to `oracle-db:1521`.

---

## Volume Architecture

### Named Volumes (Docker-managed)

| Volume Name | Container Path | Purpose | Survives `down`? |
|---|---|---|---|
| `oracle-db-26ai_data` | `/opt/oracle/oradata` | DB data files, redo logs, control files | ✅ Yes |
| `oracle-db-26ai_ords-config` | `/etc/ords/config` | ORDS pool config, metadata | ✅ Yes |
| `oracle-db-26ai_ords-logs` | `/tmp/ords` | ORDS application logs | ✅ Yes |

Named volumes are managed by Docker and stored under `/var/lib/docker/volumes/`. They persist across container restarts and `docker compose down`.

### Bind Mounts (Host-managed)

| Host Path | Container Path | Access | Purpose |
|---|---|---|---|
| `./oracle_startup/` | `/opt/oracle/scripts/startup/` | Read-only | Scripts run on every DB start |
| `./oracle_setup/` | `/opt/oracle/scripts/setup/` | Read-only | Scripts run on first creation |
| `./apex_installer/` | `/opt/oracle/apex/` | Read-only | APEX installation files |
| `./ords_secrets/` | `/opt/oracle/variables/` | Read-only | ORDS credential files |
| `./ssl/` | `/opt/oracle/ssl/` | Read-only | TLS certificates |

All bind mounts use `:ro` (read-only) to prevent containers from modifying host files.

### Volume Lifecycle

```
docker compose up -d     → Creates volumes (first run) or reuses them
docker compose down      → Stops containers, volumes PERSIST
docker compose down -v   → Stops containers, REMOVES volumes
./reset.sh               → Stops containers, REMOVES volumes
```

---

## Startup Sequence

```mermaid
sequenceDiagram
    participant DC as Docker Compose
    participant DB as Oracle DB
    participant HC as DB Health Check
    participant ORDS as ORDS

    DC->>DB: Start container
    DB->>DB: Initialize CDB/PDB (first run only)
    DB->>DB: Open database
    DB->>DB: Start listener on :1521
    DB->>DB: Run /scripts/setup/*.sql (first run only)
    DB->>DB: Run /scripts/startup/*.sql

    loop Every 30s (start_period: 10min)
        HC->>DB: healthcheck.sh
        DB-->>HC: ORA-XXXX or OK
    end

    HC-->>DC: Status: healthy
    DC->>ORDS: Start container (depends_on: service_healthy)
    ORDS->>ORDS: Initialize ORDS configuration
    ORDS->>DB: Create connection pool → oracle-db:1521/FREEPDB1
    ORDS->>ORDS: Detect APEX installer at /opt/oracle/apex
    ORDS->>DB: Install APEX (first run only)
    ORDS->>ORDS: Start Jetty on :8080
    ORDS-->>DC: Status: healthy (curl http://localhost:8080/ords/)
```

**Key dependency:** ORDS will **not** start until the Oracle DB health check reports `healthy`. This prevents ORDS from failing during DB initialization.

---

## Health Check Strategy

### Oracle Database

```yaml
healthcheck:
  test: ["CMD", "healthcheck.sh"]
  interval: 30s
  timeout: 10s
  retries: 20
  start_period: 10m
```

- Uses Oracle's built-in `healthcheck.sh` script inside the container
- `start_period: 10m` — gives the DB time to create CDB/PDB on first run
- After start period, 20 retries × 30s interval = 10 additional minutes tolerance

### ORDS

```yaml
healthcheck:
  test: ["CMD", "curl", "-fsS", "http://localhost:8080/ords/"]
  interval: 30s
  timeout: 10s
  retries: 30
  start_period: 3m
```

- Tests actual HTTP response (not just TCP port)
- `curl -fsS` fails on HTTP errors (4xx/5xx) — ensures ORDS is truly serving
- `start_period: 3m` — accounts for ORDS pool initialization and APEX install

---

## Resource Management

### Memory Allocation

```
Total recommended: 8 GB host RAM

Oracle DB container:  4 GB limit  (2 GB reserved)
  └── Oracle SGA+PGA: 2 GB max (Free edition limit)
  └── OS overhead:    ~2 GB

ORDS container:       2 GB limit  (512 MB reserved)
  └── JVM heap:       512 MB – 1 GB
  └── OS overhead:    ~512 MB
```

### Shared Memory (SHM)

Oracle requires substantial shared memory for SGA (System Global Area). Docker's default `shm_size` is 64 MB — critically insufficient.

```yaml
shm_size: ${ORACLE_SHM_SIZE:-2g}  # Minimum 2 GB
```

If SHM is too small, Oracle will fail with:
```
ORA-00845: MEMORY_TARGET not supported on this system
```

### Log Rotation

Both containers use JSON file logging with rotation:

```yaml
logging:
  driver: json-file
  options:
    max-size: "10m"    # Rotate at 10 MB
    max-file: "5"      # Keep 5 rotated files
```

Maximum disk usage per container: 50 MB of logs.

---

## Security Model

### Secrets Management

| Secret | Storage | Recommendation |
|---|---|---|
| `ORACLE_PWD` | `.env` file | Use Docker secrets in production |
| `ORDS_PWD` | `.env` file | Use Docker secrets in production |
| ORDS credentials | `./ords_secrets/` | Read-only bind mount |
| TLS certificates | `./ssl/` | Read-only bind mount |

### Network Security

- **Database port (1521)** is exposed to the host — restrict with firewall rules
- **Internal traffic** between DB and ORDS uses the `oracle_internal` bridge network
- **No container runs as root** in the official Oracle images

### File System Security

- All bind mounts are **read-only** (`:ro`)
- `.env` is listed in `.gitignore` — never committed to version control
- APEX installer is mounted read-only — containers cannot modify it

---

[← APEX Installation](apex-install.md) | [Troubleshooting →](troubleshooting.md)
