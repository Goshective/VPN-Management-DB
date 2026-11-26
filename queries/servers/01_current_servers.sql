SELECT
    s.id,
    s.name,
    s.provider,
    s.region,
    si.ip_address,
    s.rotation_days,
    s.max_active_ports,
    s.enabled
FROM servers s
LEFT JOIN server_ips si
    ON si.server_id = s.id
    AND si.valid_from <= NOW()
    AND (
        si.valid_to IS NULL
        OR si.valid_to > NOW()
    )
ORDER BY s.id;
