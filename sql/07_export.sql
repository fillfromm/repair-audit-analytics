-- CSV files for Power BI. has_error is exported as 1/0 so it can be summed.
\copy (SELECT order_no, accepted_date, status, branch_name, device_model, order_type, total_price, repair_hours, has_error::integer AS has_error FROM orders_report ORDER BY order_no) TO 'data/powerbi/orders_report.csv' WITH (FORMAT csv, HEADER)
\copy (SELECT f.order_no, f.error_type, f.detail, f.receptionist_id FROM audit_findings f ORDER BY 1, 2) TO 'data/powerbi/audit_findings.csv' WITH (FORMAT csv, HEADER)
\copy (SELECT * FROM parts_status ORDER BY 1, 2) TO 'data/powerbi/parts_status.csv' WITH (FORMAT csv, HEADER)
\copy (SELECT branch_name FROM branches ORDER BY 1) TO 'data/powerbi/branches.csv' WITH (FORMAT csv, HEADER)
