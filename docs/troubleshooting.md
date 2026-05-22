# Troubleshooting

Solutions for common issues with the Oracle Database Free 26ai + ORDS + APEX Docker stack.

---

## Table of Contents

1. [ORDS "App Unavailable"](#1-ords-app-unavailable)
2. [ORDS_PUBLIC_USER Account Locked](#2-ords_public_user-account-locked)
3. [Port Conflicts](#3-port-conflicts)
4. [APEX Static Images Not Loading](#4-apex-static-images-not-loading)
5. [ORA-01017: Invalid Username/Password](#5-ora-01017-invalid-usernamepassword)
6. [Health Check Delays](#6-health-check-delays)
7. [Container Keeps Restarting](#7-container-keeps-restarting)
8. [Cannot Pull Oracle Images](#8-cannot-pull-oracle-images)
9. [Insufficient Shared Memory](#9-insufficient-shared-memory)
10. [External Network Not Found](#10-external-network-not-found)
11. [Database Initialization Stuck](#11-database-initialization-stuck)
12. [General Debugging Commands](#12-general-debugging-commands)

---

## 1. ORDS "App Unavailable"

**Symptom:** Browsing to `http://localhost:8181/ords/` shows "503 Service Unavailable" or "App Unavailable".

**Causes and Solutions:**

### A. ORDS is still starting

ORDS needs the database to be fully healthy before it can initialize its connection pool. On first run, this can take 10-20 minutes.

```bash
# Check ORDS logs for progress
docker compose logs -f ords

# Check if DB is healthy yet
docker inspect --format='{{.State.Health.Status}}' oracle-db-26ai
```

**Wait until the DB shows `healthy` and ORDS finishes pool initialization.**

### B. Database connection pool failed

If ORDS started before the database was ready (unlikely with `depends_on: service_healthy`, but possible after a restart):

```bash
# Restart ORDS after confirming DB is healthy
docker compose restart ords

# Watch for "Pool initialized" in the logs
docker compose logs -f ords
```

### C. ORDS_PUBLIC_USER is locked

See [Section 2](#2-ords_public_user-account-locked) below.

---

## 2. ORDS_PUBLIC_USER Account Locked

**Symptom:** ORDS logs show connection failures. The ORDS_PUBLIC_USER or related accounts are locked.

**Solution:**

```bash
# Connect to the database
docker exec -it oracle-db-26ai sqlplus sys/YOUR_PASSWORD@FREEPDB1 as sysdba

# Unlock all ORDS/APEX accounts
ALTER USER ORDS_PUBLIC_USER ACCOUNT UNLOCK IDENTIFIED BY "YOUR_ORDS_PWD";
ALTER USER APEX_PUBLIC_USER ACCOUNT UNLOCK;
ALTER USER APEX_REST_PUBLIC_USER ACCOUNT UNLOCK;
ALTER USER APEX_LISTENER ACCOUNT UNLOCK;

EXIT;
```

Then restart ORDS:

```bash
docker compose restart ords
```

**Prevention:** Oracle locks accounts after failed login attempts. Ensure `ORACLE_PWD` and `ORDS_PWD` in `.env` match what was used during initial setup. If you change passwords in `.env`, you must also change them inside the database.

---

## 3. Port Conflicts

**Symptom:** `docker compose up` fails with "port is already allocated" or "address already in use".

### Check what's using the port

```bash
# Check port 1521 (Oracle)
sudo lsof -i :1521
# or
sudo ss -tlnp | grep 1521

# Check port 8181 (ORDS HTTP)
sudo lsof -i :8181

# Check port 8443 (ORDS HTTPS)
sudo lsof -i :8443
```

### Solution: Change ports in `.env`

```env
# Use alternative ports
ORACLE_PORT=1522
ORDS_HTTP_PORT=9090
ORDS_HTTPS_PORT=9443
```

Then restart:

```bash
docker compose down
docker compose up -d
```

---

## 4. APEX Static Images Not Loading

**Symptom:** APEX login page loads but looks unstyled — no CSS, JavaScript, or images.

### A. Verify images directory exists

```bash
ls -la apex_installer/apex/images/
# Should contain: apex_ui/, css/, js/, libraries/, themes/
```

If empty, re-extract the APEX zip:

```bash
cd apex_installer/
unzip apex_26.1.zip
```

### B. Check the APEX image prefix

```bash
docker exec -it oracle-db-26ai sqlplus sys/YOUR_PASSWORD@FREEPDB1 as sysdba

SELECT FLOW_IMAGE_PREFIX FROM APEX_RELEASE;
-- Expected: /i/
```

### C. Verify ORDS is serving the images

```bash
# Test a known static file
curl -sI "http://localhost:8181/i/apex_ui/css/Core.min.css"
# Should return HTTP 200
```

### D. Use a separate images mount

If the automatic detection doesn't work, explicitly mount the images directory. Uncomment in `docker-compose.yml`:

```yaml
volumes:
  - ./apex_images:/opt/oracle/apex/images:ro
```

Copy images and restart:

```bash
cp -r apex_installer/apex/images/* apex_images/
docker compose down
docker compose up -d
```

---

## 5. ORA-01017: Invalid Username/Password

**Symptom:** SQL*Plus or application connections fail with `ORA-01017: invalid username/password; logon denied`.

### Common Causes

**A. Password mismatch after `.env` change**

Changing `ORACLE_PWD` in `.env` does **not** change the database password. The password is set only during initial database creation.

```bash
# Change the password inside the database
docker exec -it oracle-db-26ai sqlplus / as sysdba

ALTER USER SYS IDENTIFIED BY "new_password";
ALTER USER SYSTEM IDENTIFIED BY "new_password";
EXIT;
```

Then update `.env` to match.

**B. Case sensitivity**

Oracle passwords are case-sensitive by default. Ensure your connection string uses the exact case.

**C. Connecting to the wrong service**

```bash
# Connect to PDB (most common)
sqlplus sys/password@localhost:1521/FREEPDB1 as sysdba

# Connect to CDB (administrative only)
sqlplus sys/password@localhost:1521/FREE as sysdba
```

---

## 6. Health Check Delays

**Symptom:** `docker compose ps` shows Oracle DB as `starting` for a long time.

**This is normal on first run.** The database must:

1. Create the Container Database (CDB)
2. Create the Pluggable Database (PDB)
3. Configure listener
4. Run setup scripts
5. Run startup scripts

**First-run timeline:**

| Phase | Duration |
|---|---|
| CDB creation | 3-5 minutes |
| PDB creation | 2-3 minutes |
| Listener startup | 30 seconds |
| Setup scripts | Varies |
| Health check passes | After all above |
| **Total** | **5-15 minutes** |

**Configuration:**

```yaml
healthcheck:
  start_period: 10m  # Docker won't mark as unhealthy during this window
  retries: 20        # 20 × 30s = 10 additional minutes after start_period
```

**Do NOT kill the container during initialization.** If you see `starting` status, let it finish. Check progress with:

```bash
docker compose logs -f oracle-db
```

---

## 7. Container Keeps Restarting

**Symptom:** Container enters a restart loop (`Restarting` status).

### Check the exit code and logs

```bash
# Get last exit code
docker inspect --format='{{.State.ExitCode}}' oracle-db-26ai

# Get last 100 lines of logs
docker compose logs --tail=100 oracle-db
docker compose logs --tail=100 ords
```

### Common causes

| Exit Code | Meaning | Solution |
|---|---|---|
| 137 | OOM Killed | Increase `ORACLE_MEM_LIMIT` in `.env` |
| 1 | Application error | Check logs for specific error |
| 143 | SIGTERM (graceful) | Normal during `docker compose down` |

### OOM Kill fix

```env
# Increase memory limits
ORACLE_MEM_LIMIT=6g
ORACLE_MEM_RESERVATION=4g
ORACLE_SHM_SIZE=3g
```

---

## 8. Cannot Pull Oracle Images

**Symptom:** `docker compose pull` fails with authentication errors.

### Solution

```bash
# 1. Log in to Oracle Container Registry
docker login container-registry.oracle.com

# 2. Enter your Oracle Account credentials
# Username: your.email@example.com
# Password: your Oracle Account password

# 3. Verify by pulling
docker pull container-registry.oracle.com/database/free:latest
```

**If login succeeds but pull fails:**

- Ensure you've accepted the license at [container-registry.oracle.com](https://container-registry.oracle.com)
- Navigate to `database/free` and `database/ords` repositories
- Click "Accept" on each license agreement

---

## 9. Insufficient Shared Memory

**Symptom:** Oracle fails to start with `ORA-00845: MEMORY_TARGET not supported` or `ORA-04031: unable to allocate shared memory`.

**Solution:** Increase `shm_size` in `.env`:

```env
ORACLE_SHM_SIZE=3g
```

Minimum is 2 GB. Restart:

```bash
docker compose down
docker compose up -d
```

---

## 10. External Network Not Found

**Symptom:** `docker compose up` fails with:

```
network oracle-db_oracle_network declared as external, but could not be found
```

**Solution:**

```bash
docker network create oracle-db_oracle_network
```

This external network allows cross-project communication. It must be created once before starting the stack. The `install.sh` script creates it automatically.

---

## 11. Database Initialization Stuck

**Symptom:** Oracle DB container has been in `starting` state for more than 30 minutes.

### Check for errors

```bash
docker compose logs oracle-db | grep -i -E "error|fail|ora-"
```

### Check disk space

```bash
df -h /var/lib/docker
# Oracle needs 10+ GB for initial database creation
```

### Check Docker resource limits

If using Docker Desktop, ensure it has enough memory allocated (8 GB recommended).

### Last resort: Reset and start fresh

```bash
./reset.sh
./install.sh
```

---

## 12. General Debugging Commands

```bash
# ─── Container Status ────────────────────────────────────────────
docker compose ps
docker inspect oracle-db-26ai | jq '.[0].State'
docker inspect ords-26 | jq '.[0].State'

# ─── Logs ─────────────────────────────────────────────────────────
docker compose logs -f                    # All services
docker compose logs -f oracle-db          # Database only
docker compose logs -f ords               # ORDS only
docker compose logs --since 5m ords       # Last 5 minutes

# ─── Shell Access ─────────────────────────────────────────────────
docker exec -it oracle-db-26ai bash       # DB container shell
docker exec -it ords-26 bash              # ORDS container shell

# ─── Database Connection ─────────────────────────────────────────
docker exec -it oracle-db-26ai sqlplus sys/YOUR_PWD@FREEPDB1 as sysdba

# ─── Network Inspection ──────────────────────────────────────────
docker network inspect oracle-db-26ai_oracle_internal
docker network inspect oracle-db_oracle_network

# ─── Volume Inspection ───────────────────────────────────────────
docker volume inspect oracle-db-26ai_data
docker volume ls | grep oracle

# ─── Resource Usage ───────────────────────────────────────────────
docker stats oracle-db-26ai ords-26

# ─── Health Check Details ────────────────────────────────────────
docker inspect --format='{{json .State.Health}}' oracle-db-26ai | jq .
docker inspect --format='{{json .State.Health}}' ords-26 | jq .

# ─── Full Health Check ───────────────────────────────────────────
./healthcheck.sh
```

---

[← Architecture](architecture.md) | [Back to README →](../README.md)
