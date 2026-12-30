-- Data quality audit. Each view returns one kind of error.

-- 1. Main check: a finished repair needs a part, but no part of that type is linked.
--    Skipped on purpose: services without parts, and customers who brought their own part.
CREATE VIEW audit_missing_part AS
SELECT DISTINCT o.order_no, 'missing_part' AS error_type,
       'No linked part for: ' || s.service_name AS detail
FROM orders o
JOIN order_services os ON os.order_no = o.order_no
JOIN services s ON s.service_name = os.service_name
WHERE o.status = 'Issued'
  AND s.required_part_type IS NOT NULL
  AND o.problem_description NOT LIKE '%customer supplied own part%'
  AND NOT EXISTS (
      SELECT 1
      FROM order_parts op
      JOIN parts p ON p.part_no = op.part_no
      WHERE op.order_no = o.order_no
        AND p.part_type = s.required_part_type
  );

-- 2. The linked part belongs to another phone model
CREATE VIEW audit_wrong_model_part AS
SELECT DISTINCT o.order_no, 'wrong_model_part' AS error_type,
       p.part_name || ' linked to ' || o.device_model AS detail
FROM orders o
JOIN order_parts op ON op.order_no = o.order_no
JOIN parts p ON p.part_no = op.part_no
WHERE p.device_model <> o.device_model;

-- 3. Price differs from the price list by more than 15%.
--    Warranty and rework orders are free, so only paid orders are checked.
CREATE VIEW audit_price_outlier AS
SELECT o.order_no, 'price_outlier' AS error_type,
       os.service_name || ': ' || os.price || ' CZK, list price ' || pl.list_price AS detail
FROM orders o
JOIN order_services os ON os.order_no = o.order_no
JOIN price_list pl ON pl.service_name = os.service_name
                  AND pl.device_model = o.device_model
WHERE o.status = 'Issued'
  AND o.order_type = 'Paid'
  AND abs(os.price - pl.list_price) > 0.15 * pl.list_price;

-- 4. Contradicting or missing fields
CREATE VIEW audit_fields AS
SELECT order_no, 'issued_before_accepted' AS error_type,
       'Accepted ' || accepted_at || ', issued ' || issued_at AS detail
FROM orders WHERE issued_at < accepted_at
UNION ALL
SELECT order_no, 'missing_issue_date', 'Status is Issued, issue date is empty'
FROM orders WHERE status = 'Issued' AND issued_at IS NULL
UNION ALL
SELECT order_no, 'missing_technician', 'Technician is empty'
FROM orders WHERE technician_id IS NULL;

-- 5. Still open more than 30 days after acceptance, as of the stock snapshot date
CREATE VIEW audit_stuck_order AS
SELECT o.order_no, 'stuck_order' AS error_type,
       o.status || ' since ' || o.accepted_at::date AS detail
FROM orders o
WHERE o.status NOT IN ('Issued', 'Cancelled')
  AND o.accepted_at < (SELECT max(snapshot_date) FROM stock) - INTERVAL '30 days';

-- 6. The same order exported more than once
CREATE VIEW audit_duplicate_row AS
SELECT order_no::integer AS order_no, 'duplicate_row' AS error_type,
       count(*) || ' identical order numbers in the export' AS detail
FROM raw_orders
GROUP BY order_no
HAVING count(*) > 1;

-- All findings together, with branch and receptionist for the breakdowns
CREATE VIEW audit_findings AS
SELECT f.order_no, f.error_type, f.detail, o.branch_id, o.receptionist_id, o.accepted_at
FROM (
    SELECT * FROM audit_missing_part
    UNION ALL SELECT * FROM audit_wrong_model_part
    UNION ALL SELECT * FROM audit_price_outlier
    UNION ALL SELECT * FROM audit_fields
    UNION ALL SELECT * FROM audit_stuck_order
    UNION ALL SELECT * FROM audit_duplicate_row
) f
JOIN orders o ON o.order_no = f.order_no;

-- Error rate per branch: share of orders with at least one finding
CREATE VIEW audit_by_branch AS
SELECT b.branch_name,
       count(DISTINCT o.order_no) AS orders,
       count(DISTINCT f.order_no) AS orders_with_errors,
       round(100.0 * count(DISTINCT f.order_no) / count(DISTINCT o.order_no), 1) AS error_rate_pct,
       count(DISTINCT f.order_no) FILTER (WHERE f.error_type = 'missing_part') AS missing_part
FROM branches b
JOIN orders o ON o.branch_id = b.branch_id
LEFT JOIN audit_findings f ON f.order_no = o.order_no
GROUP BY b.branch_name;
