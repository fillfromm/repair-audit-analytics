-- Load the CSV files. Paths are relative to the project root.

\copy branches FROM 'data/raw/branches.csv' WITH (FORMAT csv, HEADER)
\copy staff FROM 'data/raw/staff.csv' WITH (FORMAT csv, HEADER)
\copy parts FROM 'data/raw/parts.csv' WITH (FORMAT csv, HEADER)
\copy raw_orders FROM 'data/raw/orders.csv' WITH (FORMAT csv, HEADER)

-- Business rule: which services need a part, and of which type
INSERT INTO services VALUES
    ('Screen replacement',        'Screen'),
    ('Battery replacement',       'Battery'),
    ('Charging port replacement', 'Charging port'),
    ('Back glass replacement',    'Back glass'),
    ('Camera replacement',        'Camera'),
    ('Speaker replacement',       'Speaker'),
    ('Diagnostics',               NULL),
    ('Cleaning',                  NULL),
    ('Software restore',          NULL);

\copy price_list FROM 'data/raw/price_list.csv' WITH (FORMAT csv, HEADER)

-- DISTINCT removes exact duplicate rows; branch text becomes a foreign key
INSERT INTO orders
SELECT DISTINCT
    r.order_no::integer, r.accepted_at::timestamp, b.branch_id, r.issued_at::timestamp,
    r.status, r.technician_id, r.device_model, r.device_ref, r.order_type,
    r.problem_description, r.appearance, r.total_price::integer, r.payment_status,
    r.receptionist_id, r.manager_id
FROM raw_orders r
JOIN branches b ON b.branch_name = r.branch;

\copy order_services FROM 'data/raw/order_services.csv' WITH (FORMAT csv, HEADER)
\copy order_parts FROM 'data/raw/order_parts.csv' WITH (FORMAT csv, HEADER)
\copy supplier_orders FROM 'data/raw/supplier_orders.csv' WITH (FORMAT csv, HEADER)

CREATE TEMP TABLE raw_stock (snapshot_date date, branch text, part_no text, quantity integer);
\copy raw_stock FROM 'data/raw/stock.csv' WITH (FORMAT csv, HEADER)
INSERT INTO stock
SELECT s.snapshot_date, b.branch_id, s.part_no, s.quantity
FROM raw_stock s
JOIN branches b ON b.branch_name = s.branch;
