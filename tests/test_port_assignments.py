import pytest
from psycopg import errors

from scripts.db import connect


def test_alice_has_two_configurations():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                SELECT COUNT(*)
                FROM port_slots ps
                JOIN users u ON u.id = ps.user_id
                WHERE u.username = 'alice'
            """)
            assert cur.fetchone()[0] == 2


def test_active_assignments_have_start_dates():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                SELECT
                    pa.assigned_at,
                    pa.released_at
                FROM port_assignments pa
                JOIN port_slots ps ON ps.id = pa.slot_id
                JOIN users u ON u.id = ps.user_id
                WHERE pa.released_at IS NULL
                AND u.username IN (
                    'alice',
                    'bob',
                    'charlie',
                    'diana'
                );
            """)
            rows = cur.fetchall()

            assert len(rows) == 5
            assert all(start is not None for start, _ in rows)
            assert all(end is None for _, end in rows)


def test_duplicate_endpoint_rejected():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                SELECT
                    pa.server_ip_id,
                    pa.protocol,
                    pa.port_number,
                    pa.assigned_at,
                    (
                        SELECT ps2.id
                        FROM port_slots ps2
                        WHERE ps2.id <> pa.slot_id
                        LIMIT 1
                    )
                FROM port_assignments pa
                WHERE pa.released_at IS NULL
                LIMIT 1
            """)

            ip_id, protocol, port, start, other_slot = (
                cur.fetchone()
            )
            assert other_slot is not None

            with pytest.raises(errors.ExclusionViolation):
                cur.execute("""
                    INSERT INTO port_assignments (
                        slot_id,
                        server_ip_id,
                        protocol,
                        port_number,
                        assigned_at
                    )
                    VALUES (%s, %s, %s, %s, %s)
                """, (
                    other_slot, ip_id, protocol, port, start
                ))


def test_overlapping_slot_assignments_rejected():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                SELECT slot_id, server_ip_id, assigned_at
                FROM port_assignments
                WHERE released_at IS NULL
                LIMIT 1
            """)

            slot_id, ip_id, start = cur.fetchone()

            with pytest.raises(errors.ExclusionViolation):
                cur.execute("""
                    INSERT INTO port_assignments (
                        slot_id,
                        server_ip_id,
                        protocol,
                        port_number,
                        assigned_at
                    )
                    VALUES (%s, %s, 'tcp', 30000, %s)
                """, (slot_id, ip_id, start))
