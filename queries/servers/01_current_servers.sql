SELECT
    s.id,
    s.name,
    s.provider,
    s.region,
    si.ip_address,
    s.max_active_ports,
    s.enabled
FROM servers s
LEFT JOIN server_ips si
    ON si.server_id = s.id
   AND tstzrange(
       si.valid_from, si.valid_to, '[)'
   ) @> NOW()
ORDER BY s.id;
