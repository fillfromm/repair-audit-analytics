# Repair Audit & Parts Analytics for a Multi-Branch Service Center

A PostgreSQL project that audits repair orders and shows which parts each branch should reorder.

![Power BI dashboard with error rate by branch and findings by error type](docs/dashboard.png)

**Status:** the database, SQL audit, parts analytics and a one-page Power BI dashboard are done.
The tool has not been used in a real company.

## Problem

I work in operations at a multi-branch device service center in Prague. Three problems inspired this project:

1. Repair orders are audited by hand and rarely. A typical mistake is a repair with no spare part linked to it.
2. Parts are reordered by hand, so some orders are forgotten.
3. Branches keep extra stock "just in case", because nobody sees the demand across all branches.

## Data

All data is **synthetic**: 6,000 orders, 6 branches, 12 months. Volumes, prices, error rates and
branch differences are invented and do not describe any real company. There is no personal data.

The generator plants 753 errors and saves the list to `data/answer_key`, so the audit can be
checked against a known answer.

## Method

| File | What it does |
|---|---|
| `sql/01_schema.sql` | Tables, primary and foreign keys ([ERD](docs/erd.md)) |
| `sql/02_load.sql` | Loads the CSV files and removes duplicates |
| `sql/03_audit.sql` | 8 data quality checks as views |
| `sql/04_validate.sql` | Compares the audit with the planted errors |
| `sql/05_operations.sql` | Volume, repair time, top repairs |
| `sql/06_parts.sql` | Weekly demand, reorder point, transfers between branches |
| `sql/07_export.sql` | CSV files for Power BI |

The key design choice is the `services` table, which says what type of part each service needs.
The audit uses it to skip diagnostics, cleaning and software work, and to check every service in an
order separately.

## Dashboard

The Power BI page shows the number of orders, the error rate per branch and the most common error types,
with a branch filter. It uses four tables from `data/powerbi`, single-direction relationships and DAX measures.
The highlighted bar and the chart titles are DAX measures, so they change with the branch filter.
Colors and fonts come from a theme file: [`docs/powerbi_theme.json`](docs/powerbi_theme.json).

Parts analytics is available in SQL and is not on the dashboard yet.

## Results

### Measured on the synthetic data

Finding repairs without a linked part (313 planted):

| Rule | Flagged | Correct | False alarms | Missed |
|---|---|---|---|---|
| Naive: issued order with no parts at all | 892 | 285 | 607 | 28 |
| Final: part type required by each service | 313 | 313 | 0 | 0 |

- All 8 checks together found all 753 planted errors with no false alarms.
- The unlinked parts are worth 279,310 CZK at catalogue cost. Stock records would be overstated by that amount.
- 59 of 432 branch and part combinations are out of stock. For 57 of them, another branch has a surplus.

### Estimated, not measured

Assumptions: manual audit takes 4 hours a week, 48 working weeks a year. Both are placeholders to be
replaced with measured values.

| Scenario | Audit time after | Hours saved per year | Validated (pilot) |
|---|---|---|---|
| Conservative | 2 h/week | 96 | |
| Base | 1 h/week | 144 | |
| Optimistic | 0.5 h/week | 168 | |

## Limitations

- A perfect score is expected here: I know which kinds of errors the generator creates. Real data would
  contain cases the rules do not cover, so accuracy would be lower.
- Differences between branches come from the generator and are not business findings.
- The reorder point assumes roughly normal weekly demand. For parts used less than once a week this is a rough guide.
- Unlinked parts also make demand look lower than it is, so the audit should run before reordering.

## Next step

A pilot on one branch: run the audit weekly, check every flagged order by hand, and record the share of
correct flags and the time spent.

## Run it

You need PostgreSQL and Python 3. The script drops and recreates the project tables in the `repair_audit` database.

```bash
createdb repair_audit
bash scripts/run_all.sh
```

The code was written with the help of an AI assistant.
