SELECT
    s.id,
    s.name,
    si.ip_address,
    s.capacity_bytes_hour,
    s.max_active_ports,
    s.rotation_days
FROM servers s
JOIN server_ips si ON si.server_id = s.id
WHERE s.enabled = TRUE
  AND si.valid_from <= NOW()
  AND (
      si.valid_to IS NULL
      OR si.valid_to > NOW()
  )
ORDER BY s.capacity_bytes_hour DESC;
