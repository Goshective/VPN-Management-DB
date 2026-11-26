# VPN Management Database

A PostgreSQL project for managing VPN users, servers, network configurations, traffic statistics, and subscriptions.

## Technologies

- PostgreSQL — database
- Python — database operations and data simulation
- psycopg — PostgreSQL driver
- pytest — automated testing
- pgAdmin — database administration

## Main features (planned)

1. Users, VPN servers, and IP address history
2. Server-level port rotation rules
3. Historical configuration and port assignments
4. Traffic collection and analysis
5. Traffic-aware server allocation
6. Subscription and payment tracking
7. Performance analysis with large datasets

## Local setup

Create a Python virtual environment and install dependencies:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

Copy `.env.example` to `.env` and configure your PostgreSQL credentials.

Check the database connection:

```bash
python scripts/check_connection.py
```

## Project status

### Phase 1 — Repository and PostgreSQL Connection

**Goal:** Establish a reproducible local development environment connected to the existing PostgreSQL database.

**Components:**
- Git repository `vpn-management-db` with `README.md`, `.gitignore`, `.env.example`, and `requirements.txt`.
- Python virtual environment with `psycopg`, `python-dotenv`, and `pytest`.
- `scripts/db.py`: reusable connection helper using environment variables.
- `scripts/check_connection.py`: checks the database name, user, and PostgreSQL version.

**Outcome:** Code and configuration live in Git; database credentials stay in the local `.env` file. The project connects to `vpn_db` as `vpn_admin` without storing database files in GitHub.

### Phase 2 — Users, Servers, and IP Address History

**Goal:** Model VPN customers and hosting infrastructure while preserving historical server IP addresses.

**Database objects:**
- `users`: unique username, creation time, optional deactivation time.
- `servers`: server name, provider, region, capacity, maximum active ports, enabled status.
- `server_ips`: IP address and its validity period (`valid_from`, `valid_to`).
- `schema_migrations`: records executed migration files.

**Core rules:**
- Primary keys, foreign keys, `CHECK` constraints, and non-overlapping IP validity intervals.
- PostgreSQL `INET` for IPv4/IPv6 addresses, `TIMESTAMPTZ` for history, and GiST exclusion constraints.
- The original Phase 2 design contained `servers.rotation_days`; this field is **removed by Phase 3**, as the final design is IP-change-driven rather than time-driven.

**Files and operations:**
- `migrations/001_users_servers.sql`.
- `scripts/apply_migrations.py`: applies pending SQL migrations transactionally and records completed versions.
- Initial sample users/servers/IPs and queries for current IPs, historical IPs, and eligible servers.

**Outcome:** A historical infrastructure model that can answer which IP a server used at a given moment.

### Phase 3 — Persistent Configurations and Port Assignment History

**Goal:** Model multiple logical VPN configurations per user and their changing physical endpoints.

**Database objects:**
- `port_slots`: persistent logical configuration identified by `(user_id, slot_number)`, with creation and optional retirement timestamps.
- `port_assignments`: assignment of a configuration to a `server_ip_id`, protocol (`tcp`/`udp`), numeric port, and validity period (`assigned_at`, `released_at`).

**Core rules:**
- A single configuration cannot have overlapping endpoint assignments.
- An IP/protocol/port combination cannot be assigned twice during overlapping periods on the same recorded server IP.
- The final design has **no rotation interval and no per-configuration next-rotation date**. Endpoints are replaced when the server IP changes.
- Historical records are retained; logical configuration IDs do not change when an endpoint is reissued.

**Files and operations:**
- `migrations/002_port_assignments.sql`, which also drops the obsolete `servers.rotation_days` column.
- Phase 3 sample configurations and queries for current user ports, full assignment history, active server assignments, and historical endpoint ownership.
- Constraint tests for duplicate endpoints and overlapping assignments.

**Outcome:** The database can reconstruct which VPN endpoint belonged to which user at a chosen time.


### Phase 4 — Atomic Server IP Replacement

**Goal:** Reissue all active endpoints on a server whenever its IP address changes, without losing history or leaving partial updates.

**Database objects:**
- `server_ip_change_events`: audit entries identifying the old IP version, new IP version, change timestamp, and number of affected assignments.
- PostgreSQL function `change_server_ip(server_id, new_ip, effective_at)`.

**Operation:**
1. Lock the target server and validate the requested IP change.
2. Locate its current IP version and active assignments.
3. Close the old IP period and all affected assignment periods.
4. Create the new IP record and replacement assignments, preserving logical slots, protocols, and numeric ports.
5. Store an audit event and commit the transaction as a single unit.

**Files and tests:**
- `migrations/003_change_server_ip.sql`.
- `queries/servers/05_ip_change_history.sql`.
- `tests/test_ip_change.py`: verifies successful replacements, invalid changes, and transaction rollback.

**Outcome:** Server IP changes are represented as atomic, traceable changes in PostgreSQL. Updating real VPN infrastructure still requires external orchestration.


### Phase 5 — Deterministic Historical Data Generator

**Goal:** Populate the database with a realistic but reproducible historical dataset for demonstration and testing.

**Simulation design:**
- 30 simulated users and three simulated servers, using the `sim5_` prefix.
- One to three configurations per user, with initial endpoint assignments.
- Historical start date: January 1, 2025.
- Two IP changes for each server (six total), producing assignment history across three IP periods.
- Reproducible random seed (`42`), with protections against duplicate generation.

**Files and operations:**
- `scripts/generate_data.py`.
- `tests/test_simulator.py`.
- The generator calls `change_server_ip()` rather than directly manufacturing replacement assignment history.

**Outcome:** A consistent historical dataset for validating port ownership, IP replacement, and subsequent traffic reporting.


### Phase 6 — Traffic Monitoring and Analytics

**Goal:** Store traffic measurements against historical assignments and compute user/server usage over time.

**Database objects:**
- `traffic_records`: assignment ID, interval start/end, uploaded bytes, and downloaded bytes.
- `v_traffic`: view joining traffic records to assignments, slots, users, and servers.
- Constraints and triggers to prevent negative byte counts, overlapping measurement intervals, and measurements outside assignment validity periods.

**Simulation and reporting:**
- `scripts/generate_traffic.py`: generates hourly traffic over January–March 2025 for Phase 5 configurations, with differing usage profiles and occasional missing samples.
- Six SQL analytics queries: traffic for one user, traffic for all users, monthly history, server totals, top users, and server utilization.
- `tests/test_traffic.py`: checks integrity, aggregation inputs, and traffic continuity across IP changes.

**Key design decisions:**
- Store byte **increments**, not raw cumulative counter readings.
- Keep upload and download separately; aggregate across past and current assignments using persistent logical slots.
- Missing measurements indicate unknown data, not necessarily zero traffic.

**Outcome:** Queryable traffic history suitable for utilization analysis and server-selection logic.


### Phase 7 — Traffic-Aware Server Allocation

**Goal:** Automatically allocate **new** VPN configurations to eligible servers, using recent measured load when available.

**Database operation:**
- `allocate_user_config(user_id, protocol, preferred_server_id)` creates a logical slot and a free endpoint assignment transactionally.
- Select from enabled servers with a currently valid IP and remaining configured port capacity.
- Prefer recent traffic-based utilization when coverage is sufficient; otherwise rank by port utilization.
- Allocate an available TCP/UDP port in the configured range `20000–21000`.
- Use row locks and existing exclusion constraints to protect concurrent allocation.

**Files and tests:**
- `migrations/005_allocate_config.sql`.
- SQL diagnostic queries to inspect ranking and capacity.
- Python demonstration script and integration tests included in the Phase 7 implementation guide.

**Important limitation:** Phase 5–6 traffic is historical (2025), so a present-day allocation will generally use fallback port-utilization ranking unless fresh telemetry is available. Phase 7 allocates **new configurations**; it does not migrate existing ones between servers.

**Outcome:** A basic transactional allocation engine combining port availability with traffic-aware server selection.
