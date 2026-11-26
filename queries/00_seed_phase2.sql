
-- Phase 2 sample data
-- Safe to rerun without duplicating records.

INSERT INTO users (username)
VALUES
    ('alice'),
    ('bob'),
    ('charlie'),
    ('diana'),
    ('eve')
ON CONFLICT (username) DO NOTHING;

INSERT INTO servers (
    name,
    provider,
    region,
    rotation_days,
    capacity_bytes_hour,
    max_active_ports
)
VALUES
    ('nl-01', 'Hetzner', 'NL', 7, 107374182400, 500),
    ('de-01', 'Hetzner', 'DE', 14, 214748364800, 1000),
    ('fi-01', 'ExampleHost', 'FI', 30, 53687091200, 250)
ON CONFLICT (name) DO NOTHING;

-- Documentation-only IP addresses (RFC 5737)

INSERT INTO server_ips (
    server_id, ip_address, valid_from
)
SELECT
    s.id,
    CASE s.name
        WHEN 'nl-01' THEN '203.0.113.10'
        WHEN 'de-01' THEN '203.0.113.20'
        WHEN 'fi-01' THEN '203.0.113.30'
    END::inet,
    '2026-11-01 00:00:00+00'::timestamptz
FROM servers s
WHERE s.name IN ('nl-01', 'de-01', 'fi-01')
AND NOT EXISTS (
    SELECT 1
    FROM server_ips si
    WHERE si.server_id = s.id
);
