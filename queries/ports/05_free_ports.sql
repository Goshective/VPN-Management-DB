-- Available TCP endpoints on sim5_nl now.
SELECT p AS free_port
FROM servers s JOIN server_ips si ON si.server_id = s.id
 AND tstzrange(si.valid_from, si.valid_to, '[)') @> NOW()
CROSS JOIN generate_series(20000, 21000) AS p
WHERE s.name = 'sim5_nl'
  AND NOT EXISTS (
      SELECT 1 FROM port_assignments pa
      WHERE pa.server_ip_id = si.id AND pa.protocol = 'tcp'
        AND pa.port_number = p
        AND tstzrange(pa.assigned_at, pa.released_at, '[)') @> NOW()
  )
ORDER BY p LIMIT 20;
