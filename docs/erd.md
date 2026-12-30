# Entity relationship diagram

```mermaid
erDiagram
    branches ||--o{ orders : receives
    branches ||--o{ staff : employs
    branches ||--o{ stock : holds
    staff |o--o{ orders : "handles"
    orders ||--o{ order_services : contains
    orders ||--o{ order_parts : uses
    services ||--o{ order_services : "is performed in"
    services ||--o{ price_list : "is priced in"
    parts ||--o{ order_parts : "is linked in"
    parts ||--o{ stock : "is stored as"
    parts ||--o{ supplier_orders : "is bought in"

    branches {
        integer branch_id PK
        text branch_name
    }
    staff {
        text staff_id PK
        text role
        integer branch_id FK
    }
    orders {
        integer order_no PK
        timestamp accepted_at
        timestamp issued_at "NULL while open"
        text status
        integer branch_id FK
        text technician_id FK "NULL is an audit finding"
        text receptionist_id FK
        text manager_id FK
        text device_model
        text order_type
        integer total_price
    }
    services {
        text service_name PK
        text required_part_type "NULL if no part is needed"
    }
    order_services {
        integer line_id PK
        integer order_no FK
        text service_name FK
        integer price
    }
    parts {
        text part_no PK
        text part_type
        text device_model
        integer unit_cost
        integer supplier_lead_days
    }
    order_parts {
        integer line_id PK
        integer order_no FK
        text part_no FK
        integer quantity
    }
    price_list {
        text service_name PK, FK
        text device_model PK
        integer list_price
    }
    stock {
        date snapshot_date PK
        integer branch_id PK, FK
        text part_no PK, FK
        integer quantity
    }
    supplier_orders {
        text po_no PK
        text part_no FK
        integer quantity
        date ordered_at
        date received_at "NULL while in transit"
    }
```

`raw_orders` is a separate staging table. It holds the untouched export, including duplicate rows.
