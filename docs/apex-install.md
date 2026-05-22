# APEX Installation Guide

Detailed guide for installing and configuring Oracle APEX with this Docker stack.

---

## Table of Contents

1. [How APEX Installation Works](#how-apex-installation-works)
2. [Downloading APEX](#downloading-apex)
3. [Directory Setup](#directory-setup)
4. [Automatic Installation via ORDS](#automatic-installation-via-ords)
5. [Manual APEX Installation](#manual-apex-installation)
6. [Configuring APEX REST](#configuring-apex-rest)
7. [APEX Static Images](#apex-static-images)
8. [Post-Installation](#post-installation)
9. [Upgrading APEX](#upgrading-apex)

---

## How APEX Installation Works

In this stack, APEX is installed **automatically** by the ORDS container. When ORDS starts for the first time, it detects the APEX installation files mounted at `/opt/oracle/apex` and runs the installation against the Oracle Database.

**The flow:**

```
1. Oracle DB starts and becomes healthy
2. ORDS starts (depends_on: service_healthy)
3. ORDS detects APEX installer at /opt/oracle/apex
4. ORDS installs APEX into the database
5. ORDS configures APEX REST Data Services
6. APEX is ready at /ords/apex
```

> **Important:** APEX installation can take 5-15 minutes on first run. Monitor progress with `docker compose logs -f ords`.

---

## Downloading APEX

### Option 1: Download from Oracle (Recommended)

1. Visit [oracle.com/tools/downloads/apex-downloads.html](https://www.oracle.com/tools/downloads/apex-downloads.html)
2. Download the latest APEX release (e.g., `apex_26.1.zip`)
3. Accept the Oracle License Agreement

### Option 2: Download via Command Line

```bash
# You'll need an Oracle SSO cookie — browser download is easier
# After downloading, place the zip in the project directory
mv ~/Downloads/apex_26.1.zip ./apex_installer/
```

---

## Directory Setup

Extract the APEX zip into the `apex_installer/` directory:

```bash
cd apex_installer/
unzip apex_26.1.zip
```

The resulting structure must be:

```
apex_installer/
├── apex/
│   ├── apexins.sql          # Main installer
│   ├── apex_rest_config.sql # REST configuration
│   ├── apxchpwd.sql         # Change ADMIN password
│   ├── images/              # Static files (CSS, JS, images)
│   │   ├── apex_ui/
│   │   ├── css/
│   │   ├── js/
│   │   └── ...
│   ├── builder/
│   ├── core/
│   ├── utilities/
│   └── ...
└── apex_26.1.zip            # Can be deleted after extraction
```

> **Critical:** The `apex/` subdirectory must exist inside `apex_installer/`. The docker-compose.yml mounts `./apex_installer:/opt/oracle/apex:ro`, so ORDS will look for installation scripts at `/opt/oracle/apex/apex/apexins.sql`.

---

## Automatic Installation via ORDS

If the APEX files are properly placed before starting the stack, ORDS handles everything:

```bash
# Ensure APEX files are in place
ls apex_installer/apex/apexins.sql  # This file must exist

# Start the stack
docker compose up -d

# Monitor APEX installation progress
docker compose logs -f ords
```

You'll see log messages like:

```
INFO: Installing Oracle APEX...
INFO: ...This may take a few minutes.
INFO: Oracle APEX installed successfully.
INFO: Configuring APEX REST Data Services...
```

---

## Manual APEX Installation

If APEX was not detected during ORDS startup, or you need to reinstall:

### Step 1: Connect to the Database Container

```bash
docker exec -it oracle-db-26ai bash
```

### Step 2: Run the APEX Installer

```bash
cd /opt/oracle/apex/apex

sqlplus / as sysdba <<EOF
@apexins.sql SYSAUX SYSAUX TEMP /i/
EOF
```

Parameters:
- `SYSAUX` — Tablespace for APEX application data
- `SYSAUX` — Tablespace for APEX file uploads
- `TEMP` — Temporary tablespace
- `/i/` — Virtual path for APEX static images

### Step 3: Configure APEX REST

```bash
sqlplus / as sysdba <<EOF
@apex_rest_config.sql
EOF
```

You'll be prompted for passwords for `APEX_LISTENER` and `APEX_REST_PUBLIC_USER`.

### Step 4: Set the APEX ADMIN Password

```bash
sqlplus / as sysdba <<EOF
@apxchpwd.sql
EOF
```

Follow the prompts to set the ADMIN password.

### Step 5: Unlock Required Accounts

```bash
sqlplus / as sysdba <<EOF
ALTER USER APEX_PUBLIC_USER ACCOUNT UNLOCK;
ALTER USER ORDS_PUBLIC_USER ACCOUNT UNLOCK;
ALTER USER APEX_REST_PUBLIC_USER ACCOUNT UNLOCK;
ALTER USER APEX_LISTENER ACCOUNT UNLOCK;
EOF
```

### Step 6: Restart ORDS

```bash
docker compose restart ords
```

---

## APEX Static Images

APEX requires static files (JavaScript, CSS, images) to render the UI properly. These are served by ORDS from the APEX `images/` directory.

### How It Works in This Stack

The APEX images are served from the APEX installation directory mounted into the ORDS container:

```yaml
# docker-compose.yml
volumes:
  - ./apex_installer:/opt/oracle/apex:ro
```

ORDS automatically detects and serves images from `/opt/oracle/apex/apex/images/`.

### Troubleshooting Missing Images

If APEX pages load but look unstyled (no CSS/JS):

1. **Verify the images directory exists:**

```bash
ls apex_installer/apex/images/
# Should contain: apex_ui/, css/, js/, libraries/, themes/, etc.
```

2. **Check the APEX image path in the database:**

```sql
-- Connect as SYS
SELECT FLOW_IMAGE_PREFIX FROM APEX_RELEASE;
-- Should return: /i/
```

3. **Alternative: Use a separate images mount** (uncomment in docker-compose.yml):

```yaml
volumes:
  - ./apex_images:/opt/oracle/apex/images:ro
```

Copy the images directory:

```bash
cp -r apex_installer/apex/images/* apex_images/
```

---

## Post-Installation

### Access APEX

```
http://localhost:8181/ords/apex
```

### Default Admin Credentials

| Field | Value |
|---|---|
| Workspace | `INTERNAL` |
| Username | `ADMIN` |
| Password | Set during installation |

### Create Your First Workspace

1. Log in to `INTERNAL` workspace as `ADMIN`
2. **Administration** → **Manage Workspaces** → **Create Workspace**
3. Provide:
   - Workspace Name
   - Database Schema (new or existing)
   - Workspace Administrator credentials
4. Log out and sign in with the new workspace

---

## Upgrading APEX

To upgrade to a newer APEX version:

1. Download the new APEX zip
2. Stop the stack: `docker compose down`
3. Replace the contents of `apex_installer/`:

```bash
rm -rf apex_installer/apex/ apex_installer/META-INF/
cd apex_installer/ && unzip apex_NEW_VERSION.zip
```

4. Start the stack: `docker compose up -d`
5. ORDS will detect and run the upgrade automatically
6. Monitor: `docker compose logs -f ords`

> **Note:** APEX upgrades are non-destructive — your applications and data are preserved.

---

[← Installation Guide](installation.md) | [Architecture →](architecture.md)
