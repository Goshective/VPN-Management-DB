SET TIME ZONE 'UTC';

SELECT s.name AS server, s.region,
       COALESCE(SUM(t.upload_bytes), 0) AS upload_bytes,
       COALESCE(SUM(t.download_bytes), 0) AS download_bytes,
       COALESCE(SUM(t.upload_bytes::numeric + t.download_bytes), 0) AS total_bytes,
       COUNT(t.id) AS sample_count
FROM servers s
LEFT JOIN v_traffic t
       ON t.server_id = s.id
      AND t.interval_end > '2025-02-01'::timestamptz
      AND t.interval_end <= '2025-03-01'::timestamptz
WHERE s.name LIKE 'sim5_%'
GROUP BY s.id, s.name, s.region
ORDER BY total_bytes DESC;
