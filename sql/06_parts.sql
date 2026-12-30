-- Parts demand, reorder point and transfers between branches

-- Weekly usage for the last 26 full weeks, including weeks with zero usage
CREATE VIEW weekly_part_usage AS
WITH params AS (
    SELECT max(snapshot_date) AS today FROM stock
), weeks AS (
    SELECT n AS weeks_ago, today - 7 * n AS week_start, today - 7 * (n - 1) AS week_end
    FROM params CROSS JOIN generate_series(1, 26) AS n
), usage AS (
    SELECT o.branch_id, op.part_no, o.accepted_at::date AS used_on, op.quantity
    FROM order_parts op
    JOIN orders o ON o.order_no = op.order_no
)
SELECT w.week_start, b.branch_id, p.part_no, coalesce(sum(u.quantity), 0) AS used
FROM weeks w
CROSS JOIN branches b
CROSS JOIN parts p
LEFT JOIN usage u ON u.branch_id = b.branch_id AND u.part_no = p.part_no
                 AND u.used_on >= w.week_start AND u.used_on < w.week_end
GROUP BY w.week_start, b.branch_id, p.part_no;

-- Reorder point = average demand during delivery + safety stock.
-- Safety stock = 1.65 * weekly deviation * sqrt(delivery weeks), about 95% service level.
-- Delivery time is the actual average from received purchases.
CREATE VIEW parts_status AS
WITH demand AS (
    SELECT branch_id, part_no, avg(used) AS weekly_avg, stddev_samp(used) AS weekly_dev
    FROM weekly_part_usage
    GROUP BY branch_id, part_no
), delivery AS (
    SELECT part_no, avg(received_at - ordered_at) / 7.0 AS weeks
    FROM supplier_orders
    WHERE received_at IS NOT NULL
    GROUP BY part_no
), calc AS (
    SELECT d.branch_id, d.part_no, d.weekly_avg, s.quantity AS in_stock,
           ceil(d.weekly_avg * coalesce(v.weeks, p.supplier_lead_days / 7.0)
                + 1.65 * d.weekly_dev * sqrt(coalesce(v.weeks, p.supplier_lead_days / 7.0)))::integer
               AS reorder_point
    FROM demand d
    JOIN parts p ON p.part_no = d.part_no
    JOIN stock s ON s.branch_id = d.branch_id AND s.part_no = d.part_no
    LEFT JOIN delivery v ON v.part_no = d.part_no
)
SELECT b.branch_name, c.part_no, p.part_name, p.unit_cost,
       round(c.weekly_avg, 2) AS weekly_avg, c.in_stock, c.reorder_point,
       CASE WHEN c.weekly_avg = 0 THEN 'No recent demand'
            WHEN c.in_stock = 0 THEN 'Out of stock'
            WHEN c.in_stock <= c.reorder_point THEN 'Reorder'
            ELSE 'OK' END AS stock_status
FROM calc c
JOIN parts p ON p.part_no = c.part_no
JOIN branches b ON b.branch_id = c.branch_id;

-- A branch without the part, and the branch with the largest surplus above its reorder point
CREATE VIEW transfer_suggestions AS
SELECT DISTINCT ON (need.branch_name, need.part_no)
       need.branch_name AS to_branch, need.part_name,
       have.branch_name AS from_branch, have.in_stock - have.reorder_point AS spare_units
FROM parts_status need
JOIN parts_status have ON have.part_no = need.part_no
                      AND have.in_stock > have.reorder_point
WHERE need.stock_status = 'Out of stock'
ORDER BY need.branch_name, need.part_no, have.in_stock - have.reorder_point DESC, have.branch_name;

-- Catalogue cost of parts used in repairs but never linked, so stock looks higher than it is
CREATE VIEW unlinked_parts_cost AS
SELECT b.branch_name, count(*) AS unlinked_parts, sum(p.unit_cost) AS cost_czk
FROM audit_missing_part m
JOIN orders o ON o.order_no = m.order_no
JOIN order_services os ON os.order_no = o.order_no
JOIN services s ON s.service_name = os.service_name
JOIN parts p ON p.part_type = s.required_part_type AND p.device_model = o.device_model
JOIN branches b ON b.branch_id = o.branch_id
WHERE m.detail = 'No linked part for: ' || s.service_name
GROUP BY b.branch_name;
