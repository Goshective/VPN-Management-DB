"""Phase 5: read-only integration tests.

Run the Phase 5 generator before executing these tests.
"""

from scripts.db import connect


def test_fixture_counts():
    with connect() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT COUNT(*)
                FROM users
                WHERE left(username, 5) = 'sim5_'
            """)
            assert cur.fetchone()[0] == 30

            cur.execute("""
                SELECT COUNT(*)
                FROM servers
                WHERE left(name, 5) = 'sim5_'
            """)
            assert cur.fetchone()[0] == 3

            cur.execute("""
                SELECT COUNT(*)
                FROM port_slots ps
                JOIN users u ON u.id = ps.user_id
                WHERE left(u.username, 5) = 'sim5_'
            """)

            config_count = cur.fetchone()[0]
            assert 30 <= config_count <= 90

            cur.execute("""
                SELECT COUNT(*)
                FROM port_assignments pa
                JOIN port_slots ps
                    ON ps.id = pa.slot_id
                JOIN users u
                    ON u.id = ps.user_id
                WHERE left(u.username, 5) = 'sim5_'
            """)

            assert cur.fetchone()[0] == (
                config_count * 3
            )


def test_each_server_has_two_ip_change_events():
    with connect() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT
                    s.name,
                    COUNT(e.id),
                    COALESCE(
                        SUM(e.affected_assignments),
                        0
                    )
                FROM servers s
                LEFT JOIN server_ip_change_events e
                    ON e.server_id = s.id
                WHERE left(s.name, 5) = 'sim5_'
                GROUP BY s.name
            """)

            results = cur.fetchall()

            assert len(results) == 3

            assert all(
                event_count == 2
                for _, event_count, _ in results
            )

            assert all(
                affected > 0
                for _, _, affected in results
            )


def test_one_active_assignment_per_config():
    with connect() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT
                    ps.id,
                    COUNT(*) FILTER (
                        WHERE pa.released_at IS NULL
                    )
                FROM port_slots ps
                JOIN users u ON u.id = ps.user_id
                JOIN port_assignments pa
                    ON pa.slot_id = ps.id
                WHERE left(u.username, 5) = 'sim5_'
                GROUP BY ps.id
            """)

            results = cur.fetchall()

            assert len(results) >= 30

            assert all(
                active_count == 1
                for _, active_count in results
            )


def test_assignment_boundaries_match_ip_periods():
    with connect() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT COUNT(*)
                FROM port_assignments pa
                JOIN port_slots ps
                    ON ps.id = pa.slot_id
                JOIN users u
                    ON u.id = ps.user_id
                JOIN server_ips si
                    ON si.id = pa.server_ip_id
                WHERE left(u.username, 5) = 'sim5_'
                  AND (
                      pa.assigned_at < si.valid_from
                      OR (
                          si.valid_to IS NOT NULL
                          AND (
                              pa.released_at IS NULL
                              OR pa.released_at >
                                 si.valid_to
                          )
                      )
                  )
            """)

            assert cur.fetchone()[0] == 0
