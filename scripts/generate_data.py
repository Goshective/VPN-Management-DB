"""Phase 5: deterministic historical VPN data generator.

Usage:
    python scripts/generate_data.py

Creates:
    - 30 users
    - 3 servers
    - 1-3 configurations per user
    - 2 historical IP changes per server

Does not generate traffic, invoices, or payments.
"""

import random
from datetime import datetime, timedelta, timezone

from db import connect


SEED = 42
PREFIX = "sim5_"

START = datetime(
    2025, 1, 1, tzinfo=timezone.utc
)

SERVER_DEFINITIONS = (
    ("nl", "ExampleHost", "NL", 150 * 1024**3, 150),
    ("de", "ExampleHost", "DE", 200 * 1024**3, 150),
    ("fi", "ExampleHost", "FI", 100 * 1024**3, 150),
)


def insert_id(cur, query, values):
    """Execute INSERT ... RETURNING id."""
    cur.execute(query, values)
    return cur.fetchone()[0]


def main():
    rng = random.Random(SEED)

    # All operations belong to one transaction.
    with connect() as conn:
        with conn.cursor() as cur:

            # Prevent duplicate sample data.
            cur.execute(
                """
                SELECT
                    EXISTS (
                        SELECT 1
                        FROM users
                        WHERE left(username, 5) = %s
                    )
                    OR EXISTS (
                        SELECT 1
                        FROM servers
                        WHERE left(name, 5) = %s
                    )
                """,
                (PREFIX, PREFIX),
            )

            if cur.fetchone()[0]:
                raise RuntimeError(
                    "Phase 5 data already exists. "
                    "No changes were made."
                )

            # -----------------------------------
            # 1. Create simulated servers
            # -----------------------------------

            servers = []

            for i, (
                region_code,
                provider,
                region,
                capacity,
                max_ports,
            ) in enumerate(SERVER_DEFINITIONS):

                server_id = insert_id(
                    cur,
                    """
                    INSERT INTO servers (
                        name,
                        provider,
                        region,
                        capacity_bytes_hour,
                        max_active_ports
                    )
                    VALUES (%s, %s, %s, %s, %s)
                    RETURNING id
                    """,
                    (
                        f"{PREFIX}{region_code}",
                        provider,
                        region,
                        capacity,
                        max_ports,
                    ),
                )

                ip_id = insert_id(
                    cur,
                    """
                    INSERT INTO server_ips (
                        server_id,
                        ip_address,
                        valid_from
                    )
                    VALUES (%s, %s::inet, %s)
                    RETURNING id
                    """,
                    (
                        server_id,
                        f"198.51.100.{10 + 10 * i}",
                        START,
                    ),
                )

                servers.append((server_id, ip_id))

            # -----------------------------------
            # 2. Create users and configurations
            # -----------------------------------

            config_count = 0

            for user_number in range(1, 31):

                username = (
                    f"{PREFIX}user_{user_number:03}"
                )

                user_id = insert_id(
                    cur,
                    """
                    INSERT INTO users (
                        username,
                        created_at
                    )
                    VALUES (%s, %s)
                    RETURNING id
                    """,
                    (username, START),
                )

                slot_count = rng.randint(1, 3)

                for slot_number in range(
                    1, slot_count + 1
                ):

                    slot_id = insert_id(
                        cur,
                        """
                        INSERT INTO port_slots (
                            user_id,
                            slot_number,
                            created_at
                        )
                        VALUES (%s, %s, %s)
                        RETURNING id
                        """,
                        (
                            user_id,
                            slot_number,
                            START,
                        ),
                    )

                    # Choose an assigned server.
                    server_index = rng.randrange(
                        len(servers)
                    )

                    server_id, ip_id = servers[
                        server_index
                    ]

                    # Unique port number per config.
                    port = 20000 + config_count

                    protocol = (
                        "tcp"
                        if rng.random() < 0.75
                        else "udp"
                    )

                    cur.execute(
                        """
                        INSERT INTO port_assignments (
                            slot_id,
                            server_ip_id,
                            protocol,
                            port_number,
                            assigned_at
                        )
                        VALUES (%s, %s, %s, %s, %s)
                        """,
                        (
                            slot_id,
                            ip_id,
                            protocol,
                            port,
                            START,
                        ),
                    )

                    config_count += 1

            # -----------------------------------
            # 3. Simulate historical IP changes
            # -----------------------------------

            changes = 0

            for cycle, day in (
                (1, 30),
                (2, 60),
            ):

                effective_at = (
                    START + timedelta(days=day)
                )

                for i, (
                    server_id,
                    _,
                ) in enumerate(servers):

                    new_ip = (
                        f"198.51.100."
                        f"{10 + 10 * i + cycle}"
                    )

                    # Use Phase 4 database function.
                    cur.execute(
                        """
                        SELECT change_server_ip(
                            %s,
                            %s::inet,
                            %s
                        )
                        """,
                        (
                            server_id,
                            new_ip,
                            effective_at,
                        ),
                    )

                    changes += 1

    print(
        f"Created 30 users, "
        f"{len(servers)} servers, "
        f"{config_count} configurations, "
        f"and {changes} IP changes."
    )

    print(
        "Each configuration has 3 "
        "assignment records."
    )


if __name__ == "__main__":
    main()
