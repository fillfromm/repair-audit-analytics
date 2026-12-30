"""Generate a fully synthetic dataset for a multi-branch phone repair service.

Nothing here comes from a real company: volumes, prices, error rates and
branch differences are invented. No personal data is generated at all.

Usage: python3 scripts/generate_data.py
Only the standard library is needed. The fixed seed makes output reproducible.
"""

import csv
import random
from collections import defaultdict
from datetime import datetime, timedelta
from pathlib import Path

SEED = 42
ORDER_COUNT = 6000
START = datetime(2025, 12, 1)
SNAPSHOT = datetime(2026, 12, 1)  # the "today" of the dataset
ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "data" / "raw"
KEY = ROOT / "data" / "answer_key"

# branch id -> (share of orders, multiplier for data-entry errors)
BRANCHES = {1: (0.26, 0.7), 2: (0.21, 1.0), 3: (0.17, 0.8),
            4: (0.14, 1.9), 5: (0.12, 1.1), 6: (0.10, 1.5)}

# model -> (popularity, price level)
MODELS = {
    "iPhone 11": (14, 0.80), "iPhone 12": (15, 0.95), "iPhone 13": (17, 1.10),
    "iPhone 14": (12, 1.30), "iPhone 15": (8, 1.55), "iPhone XR": (6, 0.70),
    "iPhone 8": (3, 0.55), "Galaxy A52": (8, 0.70), "Galaxy S21": (7, 1.10),
    "Galaxy S23": (5, 1.45), "Redmi Note 11": (7, 0.55), "Pixel 7": (3, 1.15),
}

# service -> (popularity, base price CZK, part type or None, descriptions)
SERVICES = {
    "Screen replacement": (34, 3200, "Screen", ["cracked screen", "touch not working", "lines on display"]),
    "Battery replacement": (26, 1300, "Battery", ["battery drains fast", "phone turns off at 30%", "swollen battery"]),
    "Charging port replacement": (12, 1400, "Charging port", ["does not charge", "cable falls out"]),
    "Back glass replacement": (7, 1900, "Back glass", ["broken back glass", "cracked rear cover"]),
    "Camera replacement": (5, 2100, "Camera", ["blurry camera", "camera shows black image"]),
    "Speaker replacement": (4, 1100, "Speaker", ["no sound in calls", "speaker crackles"]),
    "Diagnostics": (6, 400, None, ["does not turn on", "restarts randomly"]),
    "Cleaning": (3, 500, None, ["dust in speaker", "port is dirty"]),
    "Software restore": (3, 800, None, ["stuck on logo", "update failed"]),
}
PART_COST_SHARE = 0.42

# error type -> base probability per eligible order
ERROR_RATES = {
    "missing_part": 0.055, "wrong_model_part": 0.012, "price_outlier": 0.018,
    "issued_before_accepted": 0.006, "missing_technician": 0.015,
    "missing_issue_date": 0.010, "stuck_order": 0.012, "duplicate_row": 0.006,
}


def pick(options, weights):
    return random.choices(options, weights=weights, k=1)[0]


def fmt(moment):
    return moment.strftime("%Y-%m-%d %H:%M") if moment else ""


def write_csv(path, header, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow(header)
        writer.writerows(rows)
    print(f"{path.relative_to(ROOT)}: {len(rows)} rows")


def make_parts():
    """Return rows and a lookup (model, part type) -> part number."""
    rows, lookup = [], {}
    for model, (_, level) in MODELS.items():
        for _, base, part_type, _ in SERVICES.values():
            if part_type is None:
                continue
            part_no = f"PT-{len(rows) + 1:03d}"
            cost = round(base * level * PART_COST_SHARE, -1)
            rows.append([part_no, f"{part_type} {model}", part_type, model,
                         int(cost), random.choice([3, 5, 7, 10, 14])])
            lookup[model, part_type] = part_no
    return rows, lookup


def make_staff():
    rows, by_role = [], defaultdict(list)
    for branch in BRANCHES:
        for role, count in (("receptionist", 2), ("technician", 3), ("manager", 1)):
            for _ in range(count):
                staff_id = f"S{len(rows) + 1:02d}"
                rows.append([staff_id, role, branch])
                by_role[branch, role].append(staff_id)
    return rows, by_role


def random_accept_time():
    while True:
        day = START + timedelta(days=random.randrange((SNAPSHOT - START).days))
        # Sundays are quiet, December is busy
        weight = 0.25 if day.weekday() == 6 else 1.0
        weight *= 1.0 if day.month == 12 else 0.8
        if random.random() < weight:
            return day + timedelta(hours=random.randint(9, 18), minutes=random.randrange(60))


def choose_error(branch, status, has_part):
    """At most one seeded error per order, so the answer key stays unambiguous."""
    finished = status == "Issued"
    eligible = {
        "missing_part": finished and has_part,
        "wrong_model_part": finished and has_part,
        "price_outlier": finished,
        "issued_before_accepted": finished,
        "missing_technician": finished,
        "missing_issue_date": finished,
        "stuck_order": finished,
        "duplicate_row": True,
    }
    roll, total = random.random(), 0.0
    for name, rate in ERROR_RATES.items():
        if eligible[name]:
            total += rate * BRANCHES[branch][1]
            if roll < total:
                return name
    return None


def main():
    random.seed(SEED)
    parts, part_lookup = make_parts()
    staff, by_role = make_staff()
    part_model = {p[0]: p[3] for p in parts}
    part_type_of = {p[0]: p[2] for p in parts}

    orders, order_services, order_parts, errors = [], [], [], []
    usage = defaultdict(int)  # (branch, part) -> pieces used in the year
    models, services = list(MODELS), list(SERVICES)

    accept_times = sorted(random_accept_time() for _ in range(ORDER_COUNT))
    for number, accepted in enumerate(accept_times, start=10001):
        branch = pick(list(BRANCHES), [b[0] for b in BRANCHES.values()])
        model = pick(models, [m[0] for m in MODELS.values()])
        chosen = [pick(services, [s[0] for s in SERVICES.values()])]
        if random.random() < 0.12:
            second = pick(services, [s[0] for s in SERVICES.values()])
            if second != chosen[0]:
                chosen.append(second)
        order_type = pick(["Paid", "Warranty", "Rework"], [90, 7, 3])
        technician = random.choice(by_role[branch, "technician"])
        description = random.choice(SERVICES[chosen[0]][3])

        needs = [part_lookup[model, SERVICES[s][2]] for s in chosen if SERVICES[s][2]]
        # Legitimate exception: the customer brought their own part
        own_part = bool(needs) and random.random() < 0.01
        if own_part:
            description += "; customer supplied own part"

        issued = accepted + timedelta(hours=min(random.lognormvariate(3.0, 1.0), 600) + 1)
        if issued.hour < 9 or issued.hour > 19:
            issued = issued.replace(hour=random.randint(9, 19))
            if issued <= accepted:
                issued += timedelta(days=1)
        if issued >= SNAPSHOT:
            issued = None
            status = pick(["Accepted", "In repair", "Waiting for parts", "Ready"], [2, 4, 3, 1])
        else:
            status = pick(["Issued", "Cancelled"], [94, 6])

        has_part = bool(needs) and not own_part
        error = choose_error(branch, status, has_part)

        prices = []
        for service in chosen:
            price = SERVICES[service][1] * MODELS[model][1] * random.uniform(0.95, 1.05)
            prices.append(int(round(price, -1)) if order_type == "Paid" else 0)
        if error == "price_outlier":
            if order_type == "Paid":
                prices[0] = int(prices[0] * random.choice([0.1, 0.4, 2.5]))
            else:
                error = None
        if error == "missing_technician":
            technician = ""
        elif error == "missing_issue_date":
            issued = None
        elif error == "issued_before_accepted":
            issued = accepted - timedelta(days=random.randint(1, 20))
        elif error == "stuck_order":
            if (SNAPSHOT - accepted).days > 60:
                issued, status = None, random.choice(["In repair", "Waiting for parts"])
            else:
                error = None

        linked = []
        if has_part and status in ("Issued", "Ready"):
            linked = list(needs)
        elif has_part and status == "In repair":
            linked = list(needs)
        if error == "missing_part":
            linked.pop(random.randrange(len(linked)))
        elif error == "wrong_model_part":
            other = random.choice([m for m in models if m != model])
            linked[0] = part_lookup[other, part_type_of[linked[0]]]
        for part_no in linked:
            order_parts.append([len(order_parts) + 1, number, part_no, 1])
            usage[branch, part_no] += 1
        for service, price in zip(chosen, prices):
            order_services.append([len(order_services) + 1, number, service, price])

        total = 0 if status == "Cancelled" else sum(prices)
        if status == "Issued":
            payment = "Paid" if total else "Not required"
        else:
            payment = "Unpaid" if total else "Not required"
        row = [number, fmt(accepted), fmt(issued), status, f"Branch {branch}", model,
               f"DEV-{random.randrange(10**6):06d}", order_type, description,
               random.choice(["scratches", "good condition", "dents on frame", "heavy wear"]),
               total, payment, random.choice(by_role[branch, "receptionist"]),
               by_role[branch, "manager"][0], technician]
        orders.append(row)
        if error == "duplicate_row":
            orders.append(list(row))
        if error:
            errors.append([number, error])

    # Stock on the snapshot date: up to ten weeks of demand plus a few pieces kept just in case
    stock = []
    for branch in BRANCHES:
        for part_no in part_model:
            weekly = usage[branch, part_no] / 52
            stock.append([fmt(SNAPSHOT)[:10], f"Branch {branch}", part_no,
                          int(round(weekly * random.uniform(0, 10))) + random.choice([0, 0, 1, 1, 2])])

    # Central warehouse purchases roughly follow total demand, once a month
    purchases = []
    for part in parts:
        part_no, lead = part[0], part[5]
        monthly = sum(usage[b, part_no] for b in BRANCHES) / 12
        for month in range(12):
            quantity = int(round(monthly * random.uniform(0.6, 1.5)))
            if quantity == 0:
                continue
            ordered = START + timedelta(days=month * 30 + random.randrange(28))
            received = ordered + timedelta(days=max(1, round(random.gauss(lead, lead * 0.3))))
            purchases.append([f"PO-{len(purchases) + 1:04d}", part_no, quantity, fmt(ordered)[:10],
                              fmt(received)[:10] if received < SNAPSHOT else ""])

    price_list = [[service, model, int(round(spec[1] * level, -1))]
                  for service, spec in SERVICES.items() for model, (_, level) in MODELS.items()]

    write_csv(RAW / "orders.csv",
              ["order_no", "accepted_at", "issued_at", "status", "branch", "device_model",
               "device_ref", "order_type", "problem_description", "appearance", "total_price",
               "payment_status", "receptionist_id", "manager_id", "technician_id"], orders)
    write_csv(RAW / "order_services.csv", ["line_id", "order_no", "service_name", "price"], order_services)
    write_csv(RAW / "order_parts.csv", ["line_id", "order_no", "part_no", "quantity"], order_parts)
    write_csv(RAW / "parts.csv", ["part_no", "part_name", "part_type", "device_model",
                                  "unit_cost", "supplier_lead_days"], parts)
    write_csv(RAW / "staff.csv", ["staff_id", "role", "branch_id"], staff)
    write_csv(RAW / "branches.csv", ["branch_id", "branch_name"], [[b, f"Branch {b}"] for b in BRANCHES])
    write_csv(RAW / "price_list.csv", ["service_name", "device_model", "list_price"], price_list)
    write_csv(RAW / "stock.csv", ["snapshot_date", "branch", "part_no", "quantity"], stock)
    write_csv(RAW / "supplier_orders.csv", ["po_no", "part_no", "quantity", "ordered_at", "received_at"], purchases)
    write_csv(KEY / "seeded_errors.csv", ["order_no", "error_type"], errors)


if __name__ == "__main__":
    main()
