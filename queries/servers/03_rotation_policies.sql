SELECT
    rotation_days,
    COUNT(*) AS server_count,
    ARRAY_AGG(name ORDER BY name) AS servers
FROM servers
GROUP BY rotation_days
ORDER BY rotation_days;
