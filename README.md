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

Phase 1 - initial repository and database connection.
