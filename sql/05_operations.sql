-- Operational analytics

-- One row per order, ready for Power BI.
-- repair_hours stays NULL when the dates are missing or contradict each other.
CREATE VIEW orders_report AS
SELECT o.order_no, o.accepted_at, o.accepted_at::date AS accepted_date, o.issued_at, o.status,
       b.branch_name, o.device_model, o.order_type, o.total_price,
       CASE WHEN o.issued_at >= o.accepted_at
            THEN round(extract(epoch FROM o.issued_at - o.accepted_at) / 3600.0, 1)
       END AS repair_hours,
       EXISTS (SELECT 1 FROM audit_findings f WHERE f.order_no = o.order_no) AS has_error
FROM orders o
JOIN branches b ON b.branch_id = o.branch_id;

CREATE VIEW branch_operations AS
SELECT branch_name,
       count(*) AS orders,
       round(count(*) / 52.0, 1) AS orders_per_week,
       round((percentile_cont(0.5) WITHIN GROUP (ORDER BY repair_hours)
              FILTER (WHERE status = 'Issued'))::numeric, 1) AS median_repair_hours
FROM orders_report
GROUP BY branch_name;

CREATE VIEW service_ranking AS
SELECT os.service_name, o.device_model, count(*) AS repairs,
       rank() OVER (ORDER BY count(*) DESC) AS position
FROM order_services os
JOIN orders o ON o.order_no = os.order_no
WHERE o.status <> 'Cancelled'
GROUP BY os.service_name, o.device_model;
