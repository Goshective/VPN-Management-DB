"""Phase 7 integration tests: configuration allocation."""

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
            cur.execute("INSERT INTO users (username) VALUES (%s) RETURNING id", (f"alloc-test-user-{suffix}",))
            user_id = cur.fetchone()[0]
            cur.execute(
                """INSERT INTO servers (name, provider, region, capacity_bytes_hour, max_active_ports)
                   VALUES (%s, 'Test', 'NL', 10000000, 2) RETURNING id""",
                (f"alloc-test-server-{suffix}",),
            )
            server_id = cur.fetchone()[0]
            cur.execute(
                "INSERT INTO server_ips (server_id, ip_address, valid_from) VALUES (%s, '192.0.2.77', NOW() - INTERVAL '1 day')",
                (server_id,),
            )
        yield conn, user_id, server_id
    finally:
        conn.rollback()
        conn.close()


def test_two_allocations_have_distinct_ports(scenario):
    conn, user_id, server_id = scenario
    with conn.cursor() as cur:
        cur.execute("SELECT allocate_user_config(%s, 'tcp', %s)", (user_id, server_id))
        first = cur.fetchone()[0]
        cur.execute("SELECT allocate_user_config(%s, 'tcp', %s)", (user_id, server_id))
        second = cur.fetchone()[0]
        assert first != second
        cur.execute(
            """SELECT ps.slot_number, pa.port_number FROM port_slots ps
               JOIN port_assignments pa ON pa.slot_id = ps.id
               WHERE ps.user_id = %s AND pa.released_at IS NULL ORDER BY ps.slot_number""",
            (user_id,),
        )
        rows = cur.fetchall()
        assert len(rows) == 2
        assert [row[0] for row in rows] == [1, 2]
        assert len({row[1] for row in rows}) == 2
        assert all(20000 <= row[1] <= 21000 for row in rows)


def test_server_capacity_is_enforced(scenario):
    conn, user_id, server_id = scenario
    for _ in range(2):
        conn.execute("SELECT allocate_user_config(%s, 'tcp', %s)", (user_id, server_id))
    with pytest.raises(errors.RaiseException):
        with conn.transaction():
            conn.execute("SELECT allocate_user_config(%s, 'tcp', %s)", (user_id, server_id))
    assert conn.execute("SELECT COUNT(*) FROM port_slots WHERE user_id = %s", (user_id,)).fetchone()[0] == 2


def test_invalid_protocol_rejected(scenario):
    conn, user_id, server_id = scenario
    with pytest.raises(errors.RaiseException):
        with conn.transaction():
            conn.execute("SELECT allocate_user_config(%s, 'icmp', %s)", (user_id, server_id))
    assert conn.execute("SELECT COUNT(*) FROM port_slots WHERE user_id = %s", (user_id,)).fetchone()[0] == 0


def test_deactivated_user_rejected(scenario):
    conn, user_id, server_id = scenario
    conn.execute("UPDATE users SET deactivated_at = NOW() WHERE id = %s", (user_id,))
    with pytest.raises(errors.RaiseException):
        with conn.transaction():
            conn.execute("SELECT allocate_user_config(%s, 'tcp', %s)", (user_id, server_id))


def test_disabled_server_rejected(scenario):
    conn, user_id, server_id = scenario
    conn.execute("UPDATE servers SET enabled = FALSE WHERE id = %s", (server_id,))
    with pytest.raises(errors.RaiseException):
        with conn.transaction():
            conn.execute("SELECT allocate_user_config(%s, 'tcp', %s)", (user_id, server_id))
