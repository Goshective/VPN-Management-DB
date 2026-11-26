import pytest
from psycopg import errors

from scripts.db import connect


def test_required_tables_exist():
    tables = [
        "users",
        "servers",
        "server_ips",
        "schema_migrations",
    ]

    with connect() as conn:
        with conn.cursor() as cur:
            for table in tables:
                cur.execute(
                    "SELECT to_regclass(%s)",
                    (f"public.{table}",),
                )
                assert cur.fetchone()[0] is not None


def test_server_rotation_days_positive():
    with connect() as conn:
        with conn.cursor() as cur:
            with pytest.raises(errors.CheckViolation):
                cur.execute("""
                    INSERT INTO servers (
                        name, provider, region,
                        rotation_days,
                        capacity_bytes_hour,
                        max_active_ports
                    )
                    VALUES (
                        'invalid-test-server', 'Test', 'Test',
                        -1, 1000, 10
                    )
                """)


def test_server_ip_overlap_rejected():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                SELECT id FROM servers
                WHERE name = 'nl-01'
            """)
            row = cur.fetchone()
            assert row is not None, "Run Phase 2 seed data first"
            server_id = row[0]

            with pytest.raises(errors.ExclusionViolation):
                cur.execute("""
                    INSERT INTO server_ips (
                        server_id,
                        ip_address,
                        valid_from
                    )
                    VALUES (
                        %s,
                        '203.0.113.99',
                        '2026-11-05 00:00:00+00'
                    )
                """, (server_id,))
