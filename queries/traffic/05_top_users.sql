SET TIME ZONE 'UTC';

SELECT u.username,
       SUM(t.upload_bytes::numeric + t.download_bytes) AS total_bytes,
       ROUND(SUM(t.upload_bytes::numeric + t.download_bytes) / POWER(1024::numeric, 3), 2) AS total_gib
FROM v_traffic t
JOIN users u ON u.id = t.user_id
WHERE u.username LIKE 'sim5_%'
  AND t.interval_end > '2025-01-01'::timestamptz
  AND t.interval_end <= '2025-04-01'::timestamptz
GROUP BY u.id, u.username
ORDER BY total_bytes DESC
LIMIT 10;
