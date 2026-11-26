
BEGIN;

CREATE TEMP TABLE seed_configs (
    username TEXT,
    slot_number INTEGER,
    server_name TEXT,
    protocol TEXT,
    port_number INTEGER
) ON COMMIT DROP;

INSERT INTO seed_configs VALUES
    ('alice', 1, 'nl-01', 'tcp', 20001),
    ('alice', 2, 'de-01', 'tcp', 20002),
    ('bob', 1, 'fi-01', 'tcp', 20003),
    ('charlie', 1, 'nl-01', 'udp', 20004),
    ('diana', 1, 'de-01', 'tcp', 20005);

-- Create user configurations.
INSERT INTO port_slots (
    user_id,
    slot_number
)
SELECT
    u.id,
    c.slot_number
FROM seed_configs c
JOIN users u ON u.username = c.username
ON CONFLICT (user_id, slot_number) DO NOTHING;

-- Assign IP/protocol/port to each configuration.
INSERT INTO port_assignments (
    slot_id,
    server_ip_id,
    protocol,
    port_number,
    assigned_at
)
SELECT
    ps.id,
    si.id,
    c.protocol,
    c.port_number,
    CURRENT_TIMESTAMP
FROM seed_configs c
JOIN users u ON u.username = c.username
JOIN port_slots ps
    ON ps.user_id = u.id
   AND ps.slot_number = c.slot_number
JOIN servers s
    ON s.name = c.server_name
JOIN server_ips si
    ON si.server_id = s.id
   AND tstzrange(
       si.valid_from, si.valid_to, '[)'
   ) @> CURRENT_TIMESTAMP
WHERE NOT EXISTS (
    SELECT 1
    FROM port_assignments pa
    WHERE pa.slot_id = ps.id
);

COMMIT;
