# Installation Guide

Complete guide for setting up Oracle Database Free 26ai + ORDS + APEX using Docker Compose.

---

## Table of Contents

1. [System Requirements](#system-requirements)
2. [Oracle Container Registry Setup](#oracle-container-registry-setup)
3. [Automated Installation](#automated-installation)
4. [Manual Installation](#manual-installation)
5. [Verifying the Installation](#verifying-the-installation)
6. [Post-Installation Steps](#post-installation-steps)
7. [Startup Timing](#startup-timing)

---

## System Requirements

### Hardware

| Resource | Minimum | Recommended |
|---|---|---|
| CPU | 2 cores (x86_64) | 4+ cores |
| RAM | 6 GB | 8+ GB |
| Disk | 15 GB free | 30+ GB free |

> **Important:** Oracle Database Free is limited to 2 CPU threads and 2 GB RAM internally. The container itself needs additional overhead (~4 GB total recommended).

### Software

| Software | Version | Install Guide |
|---|---|---|
| Docker Engine | 20.10+ | [docs.docker.com/engine/install](https://docs.docker.com/engine/install/) |
| Docker Compose | v2.0+ (plugin) | [docs.docker.com/compose/install](https://docs.docker.com/compose/install/) |
| Git | Any | [git-scm.com](https://git-scm.com/) |

### Platform Support

- **Linux (amd64)**: Native support — best performance
- **macOS (Apple Silicon)**: Works via Rosetta 2 emulation in Docker Desktop
- **Windows**: Works via Docker Desktop with WSL 2 backend

---

## Oracle Container Registry Setup

Oracle Database and ORDS images are hosted on Oracle's private container registry. You must authenticate before Docker can pull them.

### Step 1: Create an Oracle Account

Visit [profile.oracle.com/myprofile/account/create-account.jspx](https://profile.oracle.com/myprofile/account/create-account.jspx) and create a free account.

### Step 2: Accept License Agreements

1. Go to [container-registry.oracle.com](https://container-registry.oracle.com)
2. Sign in with your Oracle Account
3. In the search bar, find **database/free**
4. Click into the repository and click **"Accept"** on the license agreement
5. Repeat for **database/ords**

### Step 3: Docker Login

```bash
docker login container-registry.oracle.com
```

Enter your Oracle Account email and password when prompted. A successful login stores credentials in `~/.docker/config.json`.

### Verify Access

```bash
docker pull container-registry.oracle.com/database/free:latest
docker pull container-registry.oracle.com/database/ords:latest
```

---

## Automated Installation

The `install.sh` script handles the entire setup process:

```bash
# Clone the repository
git clone https://github.com/malek-al-edresi/oracle-free-26ai-ords-apex-26.git
cd oracle-free-26ai-ords-apex-26

# Make scripts executable
chmod +x install.sh healthcheck.sh reset.sh

# Run the installer
./install.sh
```

The installer will:

1. ✅ Verify Docker and Docker Compose are installed
2. ✅ Check available disk space and memory
3. ✅ Create `.env` from `.env.example` (if not already present)
4. ✅ Create required directories
5. ✅ Create the external Docker network
6. ✅ Remind you about Oracle Container Registry login
7. ✅ Pull the latest images
8. ✅ Start the containers
9. ✅ Display access endpoints

---

## Manual Installation

### Step 1: Clone and Configure

```bash
git clone https://github.com/malek-al-edresi/oracle-free-26ai-ords-apex-26.git
cd oracle-free-26ai-ords-apex-26

# Create your environment file
cp .env.example .env

# Edit with your preferred editor
nano .env
```

**At minimum, change these values:**

```env
ORACLE_PWD=YourSecurePassword123
ORDS_PWD=YourOrdsPassword456
```

### Step 2: Create Required Directories

```bash
mkdir -p oracle_startup oracle_setup apex_installer apex_images ords_secrets ssl
```

### Step 3: Set Up APEX (Optional but Recommended)

See [apex-install.md](apex-install.md) for APEX installation instructions.

### Step 4: Create the External Network

```bash
docker network create oracle-db_oracle_network
```

This network is declared as `external` in docker-compose.yml and must exist before starting the stack. It allows other Docker projects (e.g., JasperReports, custom APIs) to communicate with the Oracle database.

### Step 5: Start the Stack

```bash
docker compose up -d
```

### Step 6: Monitor Startup

```bash
# Follow all logs
docker compose logs -f

# Or watch a specific service
docker compose logs -f oracle-db
docker compose logs -f ords
```

---

## Verifying the Installation

### Health Check Script

```bash
./healthcheck.sh
```

This checks:
- Container health status (Docker health checks)
- ORDS HTTP endpoint responsiveness
- Oracle SQL*Net listener availability
- Container resource usage

### Manual Verification

```bash
# Check container status
docker compose ps

# Test Oracle listener
docker exec -it oracle-db-26ai sqlplus sys/YOUR_PASSWORD@FREEPDB1 as sysdba

# Test ORDS
curl -s http://localhost:8181/ords/ | head -20

# Test APEX
curl -sI http://localhost:8181/ords/apex
```

---

## Post-Installation Steps

### 1. Access APEX

Open your browser and navigate to:

```
http://localhost:8181/ords/apex
```

Default admin login:
- **Workspace:** `INTERNAL`
- **Username:** `ADMIN`
- **Password:** Set during APEX installation

### 2. Create an APEX Workspace

1. Log into APEX as `ADMIN` → `INTERNAL` workspace
2. Go to **Manage Workspaces** → **Create Workspace**
3. Provide a workspace name, schema, and admin credentials
4. Log out and log back in with the new workspace

### 3. Configure HTTPS (Production)

Place your TLS certificates in the `./ssl/` directory:

```
ssl/
├── server.key    # Private key
└── server.crt    # Certificate (or full chain)
```

ORDS will serve HTTPS on port 8443 automatically.

---

## Startup Timing

First-run startup takes significantly longer than subsequent runs:

| Phase | First Run | Subsequent Runs |
|---|---|---|
| Image pull | 5-15 min | Cached |
| DB creation | 5-10 min | Skipped |
| DB startup | — | 1-2 min |
| ORDS initialization | 2-5 min | 30-60 sec |
| APEX installation | 5-15 min | Skipped |
| **Total** | **15-45 min** | **2-4 min** |

> **Tip:** The Oracle DB health check has a `start_period` of 10 minutes. ORDS will not start until the DB passes its health check. This is normal — do not kill containers during initialization.

---

[← Back to README](../README.md) | [APEX Installation →](apex-install.md)
