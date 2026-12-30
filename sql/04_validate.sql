-- Compare the audit with the errors planted by the generator

CREATE TEMP TABLE seeded_errors (order_no integer, error_type text);
\copy seeded_errors FROM 'data/answer_key/seeded_errors.csv' WITH (FORMAT csv, HEADER)

\echo '--- Audit rules against seeded errors'
SELECT coalesce(s.error_type, f.error_type) AS error_type,
       count(s.order_no) AS seeded,
       count(s.order_no) FILTER (WHERE f.order_no IS NOT NULL) AS found,
       count(*) FILTER (WHERE s.order_no IS NULL) AS false_positives
FROM seeded_errors s
FULL JOIN (SELECT DISTINCT order_no, error_type FROM audit_findings) f
       ON f.order_no = s.order_no AND f.error_type = s.error_type
GROUP BY ROLLUP (1)
ORDER BY 1 NULLS LAST;

\echo '--- Naive missing-part rule: issued order without any linked part'
SELECT count(*) AS flagged,
       count(s.order_no) AS real_errors,
       count(*) - count(s.order_no) AS false_alarms,
       (SELECT count(*) FROM seeded_errors WHERE error_type = 'missing_part')
           - count(s.order_no) AS missed
FROM orders o
LEFT JOIN seeded_errors s ON s.order_no = o.order_no AND s.error_type = 'missing_part'
WHERE o.status = 'Issued'
  AND NOT EXISTS (SELECT 1 FROM order_parts op WHERE op.order_no = o.order_no);
