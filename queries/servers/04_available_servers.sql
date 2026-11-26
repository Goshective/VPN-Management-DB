SELECT
    s.id,
    s.name,
    si.ip_address,
    s.capacity_bytes_hour,
    s.max_active_ports
FROM servers s
JOIN server_ips si
    ON si.server_id = s.id
WHERE s.enabled = TRUE
  AND tstzrange(
      si.valid_from, si.valid_to, '[)'
  ) @> NOW()
ORDER BY s.capacity_bytes_hour DESC;
