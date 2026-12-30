-- Schema for the repair_audit database (PostgreSQL)
-- Run everything from the project root: bash scripts/run_all.sh

-- CASCADE also removes the views built on top of these tables
DROP TABLE IF EXISTS raw_orders, supplier_orders, stock, order_parts, order_services,
    price_list, orders, services, staff, parts, branches CASCADE;

-- Reference tables

CREATE TABLE branches (
    branch_id    integer PRIMARY KEY,
    branch_name  text NOT NULL UNIQUE
);

CREATE TABLE staff (
    staff_id   text PRIMARY KEY,
    role       text NOT NULL,
    branch_id  integer NOT NULL REFERENCES branches
);

CREATE TABLE parts (
    part_no             text PRIMARY KEY,
    part_name           text NOT NULL,
    part_type           text NOT NULL,
    device_model        text NOT NULL,
    unit_cost           integer NOT NULL,
    supplier_lead_days  integer NOT NULL
);

-- required_part_type is NULL for services that do not use a part
CREATE TABLE services (
    service_name        text PRIMARY KEY,
    required_part_type  text
);

CREATE TABLE price_list (
    service_name  text NOT NULL REFERENCES services,
    device_model  text NOT NULL,
    list_price    integer NOT NULL,
    PRIMARY KEY (service_name, device_model)
);

-- Exact copy of the export. No keys here, so duplicate rows survive for the audit.
CREATE TABLE raw_orders (
    order_no text, accepted_at text, issued_at text, status text, branch text,
    device_model text, device_ref text, order_type text, problem_description text,
    appearance text, total_price text, payment_status text, receptionist_id text,
    manager_id text, technician_id text
);

-- Clean table, one row per order.
-- issued_at and technician_id may be NULL: the audit has to see the gaps.
CREATE TABLE orders (
    order_no             integer PRIMARY KEY,
    accepted_at          timestamp NOT NULL,
    branch_id            integer NOT NULL REFERENCES branches,
    issued_at            timestamp,
    status               text NOT NULL,
    technician_id        text REFERENCES staff,
    device_model         text NOT NULL,
    device_ref           text NOT NULL,
    order_type           text NOT NULL,
    problem_description  text NOT NULL,
    appearance           text NOT NULL,
    total_price          integer NOT NULL,
    payment_status       text NOT NULL,
    receptionist_id      text NOT NULL REFERENCES staff,
    manager_id           text NOT NULL REFERENCES staff
);

CREATE TABLE order_services (
    line_id       integer PRIMARY KEY,
    order_no      integer NOT NULL REFERENCES orders,
    service_name  text NOT NULL REFERENCES services,
    price         integer NOT NULL
);

CREATE TABLE order_parts (
    line_id   integer PRIMARY KEY,
    order_no  integer NOT NULL REFERENCES orders,
    part_no   text NOT NULL REFERENCES parts,
    quantity  integer NOT NULL CHECK (quantity > 0)
);

CREATE TABLE stock (
    snapshot_date  date NOT NULL,
    branch_id      integer NOT NULL REFERENCES branches,
    part_no        text NOT NULL REFERENCES parts,
    quantity       integer NOT NULL,
    PRIMARY KEY (snapshot_date, branch_id, part_no)
);

CREATE TABLE supplier_orders (
    po_no        text PRIMARY KEY,
    part_no      text NOT NULL REFERENCES parts,
    quantity     integer NOT NULL,
    ordered_at   date NOT NULL,
    received_at  date
);
