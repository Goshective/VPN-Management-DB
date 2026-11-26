"""Phase 6: Generate historical VPN traffic.

Usage:
    python scripts/generate_traffic.py

Requires Phase 5 sample data and migration 004.
"""

import random
from datetime import datetime, timedelta, timezone

from db import connect


START = datetime(2025, 1, 1, tzinfo=timezone.utc)
END = datetime(2025, 4, 1, tzinfo=timezone.utc)

HOUR = timedelta(hours=1)
BATCH_SIZE = 2000
SEED = 42

INSERT_SQL = """
    INSERT INTO traffic_records (
        assignment_id,
        interval_start,
        interval_end,
        upload_bytes,
        download_bytes
    )
    VALUES (%s, %s, %s, %s, %s)
    ON CONFLICT (assignment_id, interval_start)
    DO NOTHING
"""


def hourly_floor(dt):
    """Round a timestamp down to an UTC hour."""
    return dt.replace(
        minute=0,
        second=0,
        microsecond=0,
    )


def fetch_assignments(cur):
    cur.execute(
        """
        SELECT
            pa.id,
            u.username,
            ps.slot_number,
            pa.assigned_at,
            pa.released_at
        FROM port_assignments pa
        JOIN port_slots ps
            ON ps.id = pa.slot_id
        JOIN users u
            ON u.id = ps.user_id
        WHERE u.username LIKE 'sim5_%%'
          AND pa.assigned_at < %s
          AND (
              pa.released_at IS NULL
              OR pa.released_at > %s
          )
        ORDER BY
            u.username,
            ps.slot_number,
            pa.assigned_at,
            pa.id
        """,
        (END, START),
    )
    return cur.fetchall()


def generate_samples(assignments):
    """Yield reproducible hourly traffic samples."""
    rng = random.Random(SEED)

    for (
        assignment_id,
        username,
        slot_number,
        assigned_at,
        released_at,
    ) in assignments:

        start = max(START, assigned_at)
        end = min(END, released_at or END)

        # A stable usage profile for each configuration.
        profile_rng = random.Random(
            f"{username}:{slot_number}"
        )

        base_download = profile_rng.randint(
            20_000_000,
            200_000_000,
        )
        base_upload = profile_rng.randint(
            2_000_000,
            40_000_000,
        )

        current = hourly_floor(start)

        while current < end:
            interval_start = max(current, start)
            interval_end = min(
                current + HOUR,
                end,
            )

            current += HOUR

            if interval_start >= interval_end:
                continue

            # Simulate about 2% missing measurements.
            if rng.random() < 0.02:
                continue

            # Higher usage during evening hours.
            hour = interval_start.hour

            if 18 <= hour < 24:
                activity = 1.6
            elif 0 <= hour < 7:
                activity = 0.4
            else:
                activity = 1.0

            variation = rng.uniform(0.5, 1.5)

            duration_ratio = (
                interval_end - interval_start
            ).total_seconds() / 3600

            upload = int(
                base_upload
                * activity
                * variation
                * duration_ratio
            )

            download = int(
                base_download
                * activity
                * variation
                * duration_ratio
            )

            yield (
                assignment_id,
                interval_start,
                interval_end,
                upload,
                download,
            )


def main():
    batch = []
    generated = 0

    with connect() as conn:
        with conn.cursor() as cur:
            assignments = fetch_assignments(cur)

            if not assignments:
                raise RuntimeError(
                    "No Phase 5 assignments found. "
                    "Run generate_data.py first."
                )

            for sample in generate_samples(assignments):
                batch.append(sample)
                generated += 1

                if len(batch) >= BATCH_SIZE:
                    cur.executemany(INSERT_SQL, batch)
                    batch.clear()

            if batch:
                cur.executemany(INSERT_SQL, batch)

            cur.execute(
                """
                SELECT COUNT(*)
                FROM traffic_records tr
                JOIN port_assignments pa
                    ON pa.id = tr.assignment_id
                JOIN port_slots ps
                    ON ps.id = pa.slot_id
                JOIN users u
                    ON u.id = ps.user_id
                WHERE u.username LIKE 'sim5_%%'
                  AND tr.interval_end > %s
                  AND tr.interval_end <= %s
                """,
                (START, END),
            )
            stored = cur.fetchone()[0]

    print(f"Assignments processed: {len(assignments)}")
    print(f"Measurements generated: {generated}")
    print(f"Measurements stored in period: {stored}")
    print("Traffic generation completed.")


if __name__ == "__main__":
    main()
