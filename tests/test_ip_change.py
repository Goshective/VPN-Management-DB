from uuid import uuid4

import pytest
from psycopg import errors

from scripts.db import connect


@pytest.fixture
def scenario():
    conn = connect()
    suffix = uuid4().hex

    try:
        with conn.cursor() as cur:
            cur.execute(
                "INSERT INTO users (username) VALUES (%s) RETURNING id",
                (f"phase4-user-{suffix}",),
            )
            user_id = cur.fetchone()[0]

            cur.execute(
                """
                INSERT INTO servers (
                    name, provider, region,
                    capacity_bytes_hour, max_active_ports
                )
                VALUES (%s, 'Test', 'NL', 1000000, 10)
                RETURNING id
                """,
                (f"phase4-server-{suffix}",),
            )
            server_id = cur.fetchone()[0]

            cur.execute(
                """
                INSERT INTO server_ips (server_id, ip_address, valid_from)
                VALUES (%s, '192.0.2.10', NOW() - INTERVAL '1 day')
                RETURNING id
                """,
                (server_id,),
            )
            old_ip_id = cur.fetchone()[0]

            for slot_number in (1, 2):
                cur.execute(
                    """
                    INSERT INTO port_slots (user_id, slot_number)
                    VALUES (%s, %s)
                    RETURNING id
                    """,
                    (user_id, slot_number),
                )
                slot_id = cur.fetchone()[0]

                cur.execute(
                    """
                    INSERT INTO port_assignments (
                        slot_id, server_ip_id, protocol,
                        port_number, assigned_at
                    )
                    VALUES (%s, %s, 'tcp', %s, NOW())
                    """,
                    (slot_id, old_ip_id, 20000 + slot_number),
                )

        yield conn, server_id, old_ip_id
    finally:
        conn.rollback()
        conn.close()


def test_ip_change_preserves_ports(scenario):
    conn, server_id, old_ip_id = scenario

    with conn.cursor() as cur:
        cur.execute(
            "SELECT change_server_ip(%s, '192.0.2.11', clock_timestamp())",
            (server_id,),
        )
        new_ip_id = cur.fetchone()[0]

        cur.execute(
            """
            SELECT port_number
            FROM port_assignments
            WHERE server_ip_id = %s AND released_at IS NULL
            ORDER BY port_number
            """,
            (new_ip_id,),
        )
        assert [row[0] for row in cur.fetchall()] == [20001, 20002]

        cur.execute(
            """
            SELECT COUNT(*)
            FROM port_assignments
            WHERE server_ip_id = %s AND released_at IS NOT NULL
            """,
            (old_ip_id,),
        )
        assert cur.fetchone()[0] == 2

        cur.execute(
            """
            SELECT affected_assignments
            FROM server_ip_change_events
            WHERE new_server_ip_id = %s
            """,
            (new_ip_id,),
        )
        assert cur.fetchone()[0] == 2


def test_same_ip_rejected_without_changes(scenario):
    conn, server_id, old_ip_id = scenario

    with pytest.raises(errors.RaiseException):
        with conn.transaction():  # savepoint inside fixture transaction
            conn.execute(
                "SELECT change_server_ip(%s, '192.0.2.10', clock_timestamp())",
                (server_id,),
            )

    with conn.cursor() as cur:
        cur.execute("SELECT valid_to FROM server_ips WHERE id = %s", (old_ip_id,))
        assert cur.fetchone()[0] is None


def test_operation_rolls_back_on_failure(scenario):
    conn, server_id, old_ip_id = scenario

    with pytest.raises(RuntimeError):
        with conn.transaction():
            conn.execute(
                "SELECT change_server_ip(%s, '192.0.2.11', clock_timestamp())",
                (server_id,),
            )
            raise RuntimeError("Simulated downstream failure")

    with conn.cursor() as cur:
        cur.execute("SELECT valid_to FROM server_ips WHERE id = %s", (old_ip_id,))
        assert cur.fetchone()[0] is None

        cur.execute(
            """
            SELECT COUNT(*)
            FROM port_assignments
            WHERE server_ip_id = %s AND released_at IS NULL
            """,
            (old_ip_id,),
        )
        assert cur.fetchone()[0] == 2

        cur.execute(
            "SELECT COUNT(*) FROM server_ip_change_events WHERE server_id = %s",
            (server_id,),
        )
        assert cur.fetchone()[0] == 0
