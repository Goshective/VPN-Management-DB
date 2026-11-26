"""Phase 6 integration tests; requires generated Phase 5/6 sample data."""

import pytest
from psycopg import errors

from scripts.db import connect


def test_traffic_records_exist():
    with connect() as conn, conn.cursor() as cur:
        cur.execute("""SELECT COUNT(*) FROM traffic_records tr
                       JOIN port_assignments pa ON pa.id = tr.assignment_id
                       JOIN port_slots ps ON ps.id = pa.slot_id
                       JOIN users u ON u.id = ps.user_id
                       WHERE u.username LIKE 'sim5_%'""")
        assert cur.fetchone()[0] > 10000


def test_traffic_values_nonnegative():
    with connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM traffic_records WHERE upload_bytes < 0 OR download_bytes < 0 OR interval_end <= interval_start")
        assert cur.fetchone()[0] == 0


def test_traffic_within_assignment_period():
    with connect() as conn, conn.cursor() as cur:
        cur.execute("""SELECT COUNT(*) FROM traffic_records tr
                       JOIN port_assignments pa ON pa.id = tr.assignment_id
                       WHERE tr.interval_start < pa.assigned_at
                          OR (pa.released_at IS NOT NULL AND tr.interval_end > pa.released_at)""")
        assert cur.fetchone()[0] == 0


def test_no_overlapping_measurements():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                WITH ordered AS (
                    SELECT
                        assignment_id,
                        interval_start,
                        MAX(interval_end) OVER (
                            PARTITION BY assignment_id
                            ORDER BY interval_start, id
                            ROWS BETWEEN UNBOUNDED PRECEDING
                                     AND 1 PRECEDING
                        ) AS previous_max_end
                    FROM traffic_records
                )
                SELECT COUNT(*)
                FROM ordered
                WHERE previous_max_end > interval_start
            """)

            assert cur.fetchone()[0] == 0



def test_view_matches_base_table():
    with connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT (SELECT COUNT(*) FROM traffic_records), (SELECT COUNT(*) FROM v_traffic)")
        base_count, view_count = cur.fetchone()
        assert base_count == view_count


def test_invalid_traffic_rejected():
    with connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT assignment_id, interval_start, interval_end FROM traffic_records LIMIT 1")
        row = cur.fetchone()
        assert row is not None
        with pytest.raises(errors.CheckViolation):
            with conn.transaction():
                cur.execute("""INSERT INTO traffic_records
                    (assignment_id, interval_start, interval_end, upload_bytes, download_bytes)
                    VALUES (%s, %s, %s, -1, 100)""", row)


def test_traffic_after_ip_change():
    with connect() as conn, conn.cursor() as cur:
        cur.execute("""SELECT COUNT(DISTINCT pa.id) FROM traffic_records tr
                       JOIN port_assignments pa ON pa.id = tr.assignment_id
                       JOIN port_slots ps ON ps.id = pa.slot_id
                       JOIN users u ON u.id = ps.user_id
                       WHERE u.username = 'sim5_user_001'""")
        assert cur.fetchone()[0] >= 3
