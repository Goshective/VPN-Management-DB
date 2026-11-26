SET TIME ZONE 'UTC';

SELECT u.id, u.username,
       COALESCE(SUM(t.upload_bytes), 0) AS upload_bytes,
       COALESCE(SUM(t.download_bytes), 0) AS download_bytes,
       COALESCE(SUM(t.upload_bytes::numeric + t.download_bytes), 0) AS total_bytes,
       COUNT(t.id) AS sample_count
FROM users u
LEFT JOIN v_traffic t
       ON t.user_id = u.id
      AND t.interval_end > '2025-02-01'::timestamptz
      AND t.interval_end <= '2025-03-01'::timestamptz
WHERE u.username LIKE 'sim5_%'
GROUP BY u.id, u.username
ORDER BY total_bytes DESC;
