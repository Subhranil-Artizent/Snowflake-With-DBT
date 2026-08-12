# Airbnb Analytics Pipeline: Snowflake + dbt

This repository contains an end-to-end analytics pipeline for Airbnb host,
listing, and booking data. dbt reads raw tables from Snowflake, applies data
quality rules and transformations, and creates reporting-ready
Snowflake-managed Apache Iceberg tables.

The guide is written for developers, data engineers, reviewers, and new team
members. Start with the Quick start section, then use the later sections when
you need implementation details or production guidance.

## End-to-end overview

1. Load the three raw tables into `AIRBNB.STAGING`.
2. Create and activate a Python environment.
3. Install dbt Core with the Snowflake adapter.
4. Configure the `airbnb_dbt` profile.
5. Run `dbt debug`, `dbt parse`, and `dbt ls`.
6. Confirm that the profile points to an approved target database.
7. Bootstrap `PIPELINE_METADATA`, then build Bronze, Silver, and Gold.
8. Review tests, Snowflake row counts, Iceberg tables, and dbt documentation.

Steps 7 and 8 that execute models or tests use Snowflake compute. Step 7 also
creates or modifies Snowflake objects.

## Current validation status

The standalone copy has been validated with:

- Python 3.12.0
- dbt Core 1.12.0
- dbt Snowflake adapter 1.12.0
- a valid dbt project and Snowflake profile
- a successful Snowflake connection test
- a successful `dbt parse`

A full build of the current standalone code has not been certified. A previous
build artifact records a Snowflake compilation failure caused by `hash(*)`
inside the window ordering in `deduplicate_by_key`. The same expression
is still present in `macros/reusable_transformations.sql`. Treat this as a
deployment blocker until the macro is corrected and a complete `dbt build`
passes.

## Safety first

Editing or saving a local SQL, YAML, or Markdown file does not automatically
change Snowflake. Snowflake changes only when a command executes SQL against
the warehouse.

This project reads from the fixed source location:

```text
AIRBNB.STAGING.HOSTS
AIRBNB.STAGING.LISTINGS
AIRBNB.STAGING.BOOKINGS
```

The database in the active dbt profile controls where models are written. The
custom schema macro writes the main layers to exact schema names:

```text
<target database>.BRONZE
<target database>.SILVER
<target database>.CONTROL
<target database>.GOLD
```

Changing only `schema:` in `profiles.yml` does not isolate these
layers. Use a separate target database such as `AIRBNB_DBT_DEV` for safe
development. Only the optional `demo` model uses the normal profile schema,
and that model also contains a hard-coded read from `AIRBNB.BRONZE`. Exclude
it from isolated builds.

### Command impact

| Command or action | Snowflake impact |
|---|---|
| Edit or save a project file | Local only |
| `dbt --version`, `dbt parse`, `dbt ls` | Local validation; no Snowflake table changes |
| `dbt debug` | Tests the connection; does not change relations |
| `dbt compile` | Reads runtime metadata in this project; no relation changes, but it can use warehouse compute |
| `dbt test`, `dbt source freshness` | Runs queries and uses compute; current tests do not store failures |
| `dbt run`, `dbt build` | Creates, replaces, or merges Snowflake objects |
| `dbt seed`, `dbt snapshot`, `dbt retry`, `dbt run-operation` | Can change Snowflake, depending on selection and implementation |
| Any write command with `--full-refresh` | Rebuilds selected relations; treat as a controlled/destructive operation |
| `dbt clean` | Deletes local `target` and `dbt_packages`; does not change Snowflake |

Never run a write command until `dbt debug` shows the intended target
database, role, warehouse, and user.

## Architecture

```text
Files or source system
        |
        v
AIRBNB.STAGING (existing raw Snowflake tables)
        |
        v
BRONZE (incremental managed-Iceberg current state)
        |
        v
SILVER (cleaned, validated, deduplicated managed-Iceberg data)
        |
        +------------------------------+
        |                              |
        v                              v
GOLD dimensions and facts       GOLD OBT
        |
        v
GOLD performance marts
        ^
        |
CONTROL.PIPELINE_METADATA
```

dbt uses `source()` for the three staging tables and `ref()` for
model-to-model dependencies. Those references create the DAG, so dbt runs
models in dependency order.

## Data layers and models

| Layer | Models | Purpose and materialization |
|---|---|---|
| Source | `HOSTS`, `LISTINGS`, `BOOKINGS` | Existing tables in `AIRBNB.STAGING`; this repository does not load them |
| Bronze | `bronze_hosts`, `bronze_listings`, `bronze_bookings` | Incremental merge, one current row per business key, managed Iceberg |
| Silver | `silver_hosts`, `silver_listings`, `silver_bookings` | Cleaning, validation, deduplication, derived columns, incremental managed Iceberg |
| Control | `pipeline_metadata` | Runtime configuration for metadata-driven Gold marts; incremental native Snowflake table |
| Gold dimensions | `dim_hosts`, `dim_listings`, `dim_date` | Current dimensions and calendar; rebuilt managed-Iceberg tables |
| Gold facts | `fact_bookings`, `fact_booking_operations` | Booking-grain incremental managed-Iceberg facts |
| Gold marts | `obt`, `city_performance`, `host_performance`, `monthly_performance` | Reporting tables; rebuilt managed Iceberg |
| Demo | `demo` | Optional view; exclude from normal isolated builds |

The parsed project currently contains 17 models, 3 sources, 15 project macros,
and 130 data-test nodes. These counts can change as the project evolves.

### Data flow by entity

```text
HOSTS    -> bronze_hosts    -> silver_hosts    -> dim_hosts
LISTINGS -> bronze_listings -> silver_listings -> dim_listings
BOOKINGS -> bronze_bookings -> silver_bookings -> dim_date
                                             \-> fact_bookings
                                             \-> fact_booking_operations

Bronze hosts + listings + bookings -> obt

fact_bookings + dimensions + pipeline metadata
    -> city_performance
    -> host_performance
    -> monthly_performance
```

The OBT intentionally reads Bronze. It can therefore contain records that the
stricter Silver booking rules exclude.

## Required source data

The source tables must already exist before dbt is run. There are no source
loading models, seeds, or ingestion workflows in this repository.

### `AIRBNB.STAGING.HOSTS`

Required columns:

`host_id`, `host_name`, `host_since`, `is_superhost`,
`response_rate`, `created_at`

### `AIRBNB.STAGING.LISTINGS`

Required columns:

`listing_id`, `host_id`, `property_type`, `room_type`,
`city`, `country`, `accommodates`, `bedrooms`,
`bathrooms`, `price_per_night`, `created_at`

### `AIRBNB.STAGING.BOOKINGS`

Required columns:

`booking_id`, `listing_id`, `booking_date`,
`nights_booked`, `booking_amount`, `cleaning_fee`,
`service_fee`, `booking_status`, `created_at`

The sample dataset normally contains 200 hosts, 500 listings, and 5,000
bookings. Downstream counts can be lower because duplicate versions, invalid
rows, and one-night bookings are handled by project rules.

### Load the sample files with Snowsight

If the raw tables do not yet exist:

1. Create or select the `AIRBNB` database and `STAGING` schema.
2. In Snowsight, choose **Add Data** and **Load data into a Table**.
3. Upload the Hosts file and create or select `STAGING.HOSTS`.
4. Repeat for `STAGING.LISTINGS` and `STAGING.BOOKINGS`.
5. Confirm that the CSV headers map to the required columns listed above.
6. Finish the load and run the row-count query below.

File ingestion is an upstream responsibility. dbt begins after these source
tables are available.

Verify the sources in Snowflake:

```sql
select 'HOSTS' as table_name, count(*) as row_count
from AIRBNB.STAGING.HOSTS
union all
select 'LISTINGS', count(*)
from AIRBNB.STAGING.LISTINGS
union all
select 'BOOKINGS', count(*)
from AIRBNB.STAGING.BOOKINGS;
```

## Prerequisites

Install or obtain:

- Python 3.12
- Git
- a Snowflake account
- a running Snowflake warehouse
- permission to read `AIRBNB.STAGING`
- permission to create schemas and tables in the selected target database
- Snowflake support for Snowflake-managed Iceberg tables

Use a dedicated dbt role for daily work. Do not use `ACCOUNTADMIN` as the
normal execution role.

## Quick start for this standalone copy

Open PowerShell:

```powershell
cd C:\Users\subhranilroy\Downloads\airbnb_dbt_standalone
& .\.venv\Scripts\Activate.ps1

dbt --version
dbt debug
dbt parse --no-partial-parse
dbt ls
```

The successful `dbt debug` output must show this project path and the
standalone Python path:

```text
...\Downloads\airbnb_dbt_standalone\dbt_project.yml
...\Downloads\airbnb_dbt_standalone\.venv\Scripts\python.exe
```

The PyPI message saying the latest dbt version could not be determined is
non-fatal when the installed Core and Snowflake adapter versions are displayed.

Do not continue to the write commands until the target database shown by
`dbt debug` is the database you intend to change.

## Install on a new machine

### Windows PowerShell

```powershell
cd <project-folder>
py -3.12 -m venv .venv
& .\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
python -m pip install "dbt-snowflake==1.12.0"
dbt --version
```

If activation is blocked by the PowerShell execution policy, allow scripts only
for the current terminal and activate again:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
& .\.venv\Scripts\Activate.ps1
```

If company policy blocks the generated `dbt.exe`, define a temporary dbt
function in that PowerShell session:

```powershell
function dbt { python -c "from dbt.cli.main import cli; cli()" @args }
dbt --version
```

The function must be defined again in each new terminal session.

### macOS or Linux

```bash
cd <project-folder>
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install "dbt-snowflake==1.12.0"
dbt --version
```

Do not copy or commit `.venv`. Virtual environments contain
machine-specific paths. Add `.venv/` to `.gitignore` before
committing this project.

## Configure the Snowflake connection

dbt reads its profile from:

- Windows: `%USERPROFILE%\.dbt\profiles.yml`
- macOS/Linux: `~/.dbt/profiles.yml`

The top-level profile name must be `airbnb_dbt`, because
`dbt_project.yml` contains `profile: airbnb_dbt`.

Use environment variables or browser authentication. Never commit a password,
private key, token, account identifier, or personal username to this repository.

Example development profile:

```yaml
airbnb_dbt:
  target: dev

  outputs:
    dev:
      type: snowflake
      account: "{{ env_var('SNOWFLAKE_ACCOUNT') }}"
      user: "{{ env_var('SNOWFLAKE_USER') }}"
      authenticator: externalbrowser
      role: AIRBNB_DBT_ROLE
      warehouse: AIRBNB_DBT_WH
      database: AIRBNB_DBT_DEV
      schema: DBT_SCHEMA
      threads: 4

    prod:
      type: snowflake
      account: "{{ env_var('SNOWFLAKE_ACCOUNT') }}"
      user: "{{ env_var('SNOWFLAKE_USER') }}"
      authenticator: externalbrowser
      role: AIRBNB_DBT_ROLE
      warehouse: AIRBNB_DBT_WH
      database: AIRBNB
      schema: DBT_SCHEMA
      threads: 4
```

Set the environment variables in PowerShell:

```powershell
$env:SNOWFLAKE_ACCOUNT = "organization-account"
$env:SNOWFLAKE_USER = "your_username"
```

With the example `dev` target, dbt reads raw data from
`AIRBNB.STAGING` but writes transformed objects to:

```text
AIRBNB_DBT_DEV.BRONZE
AIRBNB_DBT_DEV.SILVER
AIRBNB_DBT_DEV.CONTROL
AIRBNB_DBT_DEV.GOLD
```

## One-time Snowflake administration

Ask a Snowflake administrator to create or approve the role, warehouse, and
development database. The following is an example, not a command to run
blindly:

```sql
use role SECURITYADMIN;

create role if not exists AIRBNB_DBT_ROLE;
grant role AIRBNB_DBT_ROLE to user <YOUR_USER>;

use role SYSADMIN;

create warehouse if not exists AIRBNB_DBT_WH
  warehouse_size = 'XSMALL'
  auto_suspend = 60
  auto_resume = true;

create database if not exists AIRBNB_DBT_DEV;

grant usage on warehouse AIRBNB_DBT_WH to role AIRBNB_DBT_ROLE;

grant usage on database AIRBNB to role AIRBNB_DBT_ROLE;
grant usage on schema AIRBNB.STAGING to role AIRBNB_DBT_ROLE;
grant select on all tables in schema AIRBNB.STAGING to role AIRBNB_DBT_ROLE;
grant select on future tables in schema AIRBNB.STAGING to role AIRBNB_DBT_ROLE;

grant usage on database AIRBNB_DBT_DEV to role AIRBNB_DBT_ROLE;
grant create schema on database AIRBNB_DBT_DEV to role AIRBNB_DBT_ROLE;
```

Your organization may use managed-access schemas, different roles, or a
different authentication method. Follow its access-control process.

## Validate before deployment

Run:

```powershell
dbt --version
dbt debug
dbt parse --no-partial-parse
dbt ls
```

Expected result:

- dbt Core and the Snowflake adapter are both 1.12.0.
- `dbt debug` ends with `All checks passed!`.
- The Python path and project path point to this standalone folder.
- `dbt parse` finishes without a compilation error.
- `dbt ls` lists the expected models and tests.

`dbt parse` does not need to query Snowflake. Full `dbt compile`
does query `<target database>.CONTROL.PIPELINE_METADATA` in this project,
so the control table and a live warehouse must already be available.

## First deployment from scratch

The following steps change Snowflake. Run them only after:

1. The three source tables exist.
2. `dbt debug` shows the approved target database.
3. The known `hash(*)` deduplication blocker has been corrected.
4. The change has been reviewed for the intended environment.

### Option A: clear layer-by-layer deployment

Bootstrap the control table first:

```powershell
dbt build --select pipeline_metadata
```

Then build each transformation layer:

```powershell
dbt build --select path:models/bronze
dbt build --select path:models/silver
dbt build --select path:models/gold
```

Finally run the complete test set without the optional demo view:

```powershell
dbt test --exclude demo
```

### Option B: normal full deployment after metadata bootstrap

```powershell
dbt build --select pipeline_metadata
dbt build --exclude demo
```

The second command automatically follows the `ref()` dependency order,
creates or merges models, and runs associated data tests.

### Why metadata is bootstrapped separately

The performance marts load their execution-time SQL configuration from
`CONTROL.PIPELINE_METADATA`. That table does not exist in a brand-new
target database. Building `pipeline_metadata` first creates it from the
fallback configuration in `dbt_project.yml`.

## Daily development workflow

1. Activate the project environment.
2. Confirm the selected target with `dbt debug`.
3. Edit only the required model, macro, test, or YAML file.
4. Run `dbt parse --no-partial-parse`.
5. Compile or list the selected model.
6. Build the smallest safe selection in the development database.
7. Review results and warnings.
8. Run the full development build before promotion.

Example for a Silver booking change:

```powershell
dbt parse --no-partial-parse
dbt compile --select silver_bookings
dbt build --select silver_bookings+
```

The trailing `+` selects downstream dependants. It can rebuild several
Gold models, so inspect the selection first:

```powershell
dbt ls --select silver_bookings+
```

## Incremental loads and upserts

Bronze, Silver, `fact_bookings`, and
`fact_booking_operations` use Snowflake `MERGE`-based incremental
materializations.

- `host_id` is the merge key for host models.
- `listing_id` is the merge key for listing models.
- `booking_id` is the merge key for booking models.
- A new key is inserted.
- An existing key is updated.
- Rows are matched by the key, not by a physical row position.

The project rereads a three-day `created_at` lookback window. This allows
late-arriving records and repeated source deliveries to be merged again.
`row_number()` chooses one current row per key.

The current source does not provide a reliable ingestion sequence,
`updated_at`, or deletion marker. Therefore:

- same-key versions are ordered by `created_at`;
- conflicting versions with the same key and timestamp are a blocking error;
- hard deletes cannot be safely inferred during an incremental merge;
- an approved refresh is required to remove stale rows after an authoritative
  source deletion.

## Silver transformations

### Hosts

- trims host names;
- replaces a null superhost flag with `false`;
- accepts response rates only from 0 through 100;
- removes null keys;
- keeps one current row per `host_id`.

### Listings

- standardizes property type, room type, and city with title-style casing;
- standardizes country to uppercase;
- requires positive price and capacity;
- requires non-negative bedroom and bathroom counts;
- derives `price_per_guest`;
- keeps one current row per `listing_id`.

### Bookings

- standardizes status to lowercase;
- allows only `confirmed` and `cancelled`;
- requires positive nights and non-negative amounts;
- applies the analytical rule `nights_booked > 1`;
- derives `checkout_date`;
- calculates `total_amount` as booking amount plus nullable fees;
- derives `is_cancelled`;
- keeps one current row per `booking_id`.

## Gold outputs

### Dimensions

- `dim_hosts`: one current row per host.
- `dim_listings`: one current row per listing.
- `dim_date`: one row per calendar date across the Silver booking range.

Hosts and listings use Type 1 current-state behavior. The source does not
contain the effective dates, update sequence, or deletion indicators needed for
honest SCD Type 2 history.

### Facts

`fact_bookings` has one row per booking and joins the three dimensions.
It calculates:

- total and per-night amounts;
- confirmed revenue;
- cancelled amount;
- cancellation status;
- long-stay status.

`fact_booking_operations` also has one row per booking. It adds:

- a validity result and reason;
- source-system information;
- dbt load timestamp;
- dbt invocation identifier;
- reconciliation-focused revenue fields.

### Reporting marts

- `obt`: a wide Bronze-level booking, listing, and host table.
- `city_performance`: listings, bookings, cancellations, and revenue by
  country and city.
- `host_performance`: listings, bookings, cancellations, and revenue by
  host.
- `monthly_performance`: monthly booking, cancellation, stay, and
  revenue measures.

## Metadata-driven Gold pipeline

The three performance marts use the same Jinja macro:

```text
generate_gold_model(model_name)
```

The macro reads these configuration fields:

- `BASE_MODEL`
- `BASE_ALIAS`
- `SELECT_COLUMNS`
- `JOINS`
- `FILTERS`
- `GROUP_BY_COLUMNS`
- `HAVING_CLAUSE`
- `IS_ACTIVE`

At parse time, dbt uses `vars.gold_pipeline` in
`dbt_project.yml`. At execution time, it reads the active row from:

```text
<target database>.CONTROL.PIPELINE_METADATA
```

The macro validates JSON structure and rejects common destructive SQL tokens,
comments, and statement separators. Metadata access must still be restricted
and every change reviewed.

Example approved development change:

```sql
update AIRBNB_DBT_DEV.CONTROL.PIPELINE_METADATA
set FILTERS = parse_json('["f.total_amount > 500"]')
where MODEL_NAME = 'city_performance';
```

Rebuild only the affected mart:

```powershell
dbt build --select city_performance
```

A normal run of `pipeline_metadata` inserts only missing configuration
rows. It deliberately preserves existing Snowflake rows. Editing
`dbt_project.yml` therefore does not overwrite existing runtime metadata.

To deliberately reset metadata from YAML:

```powershell
dbt build --full-refresh --select pipeline_metadata
dbt build --select city_performance host_performance monthly_performance
```

The first command replaces the control table and can erase approved runtime
changes. Use it only through a reviewed recovery or migration process.

## Data quality and testing

Run all tests:

```powershell
dbt test --exclude demo
```

Run tests for one model and its dependencies:

```powershell
dbt test --select +fact_bookings
```

The project checks:

- required and unique keys;
- accepted booking statuses;
- relationships between hosts, listings, dates, and facts;
- valid response rates, capacity, and monetary values;
- duplicate and ambiguous source versions;
- Silver-to-Bronze reconciliation;
- date dimension continuity;
- fact calculations and non-negative metrics;
- metadata completeness and SQL safety;
- hard-delete and stale-current-state conditions.

Two intentional test categories use warning severity:

- duplicate source keys, because versioned records are deduplicated;
- well-formed one-night bookings, because they are outside the Silver serving
  scope.

Malformed records and conflicting versions that share the same key and
`created_at` are errors.

Source freshness is configured using `created_at`:

- warning after 24 hours;
- error after 72 hours.

Run freshness separately:

```powershell
dbt source freshness
```

Static demonstration data may fail freshness even when transformations are
correct. Decide whether freshness applies before using it as a release gate.

## Verify results in Snowflake

For the isolated development target:

```sql
show schemas in database AIRBNB_DBT_DEV;
show iceberg tables in database AIRBNB_DBT_DEV;

select count(*) from AIRBNB_DBT_DEV.BRONZE.BRONZE_HOSTS;
select count(*) from AIRBNB_DBT_DEV.BRONZE.BRONZE_LISTINGS;
select count(*) from AIRBNB_DBT_DEV.BRONZE.BRONZE_BOOKINGS;

select count(*) from AIRBNB_DBT_DEV.SILVER.SILVER_HOSTS;
select count(*) from AIRBNB_DBT_DEV.SILVER.SILVER_LISTINGS;
select count(*) from AIRBNB_DBT_DEV.SILVER.SILVER_BOOKINGS;

select count(*) from AIRBNB_DBT_DEV.GOLD.FACT_BOOKINGS;
select count(*) from AIRBNB_DBT_DEV.GOLD.DIM_HOSTS;
select count(*) from AIRBNB_DBT_DEV.GOLD.DIM_LISTINGS;
select count(*) from AIRBNB_DBT_DEV.GOLD.DIM_DATE;

select *
from AIRBNB_DBT_DEV.GOLD.MONTHLY_PERFORMANCE
order by BOOKING_MONTH;
```

Use the database shown by `dbt debug`; do not copy the development
database name into a production query without review.

## Generate dbt documentation

The control table must exist because full compilation reads runtime metadata:

```powershell
dbt docs generate
dbt docs serve --port 8080
```

Open `http://localhost:8080`. The generated site shows model
descriptions, columns, tests, sources, and lineage.

## Full refresh and recovery

Do not use `--full-refresh` as a routine incremental command. It can
replace selected tables.

Use a controlled refresh when:

- an approved schema contract changes;
- a source hard delete must be reflected;
- data older than the three-day lookback must be replayed;
- the incremental target is known to be inconsistent.

Inspect the affected DAG first:

```powershell
dbt ls --select bronze_bookings+
```

Then, in an approved environment:

```powershell
dbt build --full-refresh --select bronze_bookings+
```

Validate row counts, reconciliation tests, and business totals after the
refresh.

## Optional Snowflake operational control plane

`analyses/snowflake_booking_control_plane.sql` contains reviewed
patterns for a Snowflake stream, Snowflake Scripting procedure, and scheduled
task around `fact_booking_operations`.

Analysis files are compiled but are not executed by `dbt build`. Deploy
that SQL separately through an approved migration. Review the warehouse name,
permissions, schedule, cost, and task state first. The task-resume statement is
intentionally commented out.

## Troubleshooting

### `dbt.exe` is blocked or shows Access denied

Activate the environment and define the session fallback:

```powershell
& .\.venv\Scripts\Activate.ps1
function dbt { python -c "from dbt.cli.main import cli; cli()" @args }
dbt --version
```

### `Nothing to do`

Use dbt selectors, not a plain folder string:

```powershell
dbt ls --select path:models/gold
dbt build --select path:models/gold
```

### Source `staging.<table>` was not found

Confirm:

- `models/sources/sources.yml` exists;
- the source is called `staging`;
- table names are `hosts`, `listings`, and `bookings`;
- `AIRBNB.STAGING` exists and the dbt role has `SELECT`.

### Metadata table was not found

Run the bootstrap against the intended target database:

```powershell
dbt build --select pipeline_metadata
```

### Snowflake reports error 002079 for `hash(*)`

The current deduplication macro uses `hash(*)` in a window
`ORDER BY`. That is a known deployment blocker in this version. Replace
it with an approved deterministic tie-breaker supported by Snowflake—preferably
a source-provided immutable ingestion sequence—or an explicit hash of the model
columns. Re-run parsing, compilation, and the complete development build before
promotion.

### Tables appear in `BRONZE` instead of `DBT_SCHEMA_BRONZE`

This is expected. `generate_schema_name` returns the custom layer name
directly. The profile schema does not prefix Bronze, Silver, Control, or Gold.

### A table has zero rows

Check, in order:

1. the source row count;
2. the model's compiled SQL;
3. the `nights_booked > 1` Silver rule;
4. invalid status or amount filters;
5. incremental watermark values;
6. dbt test and run logs.

### Source freshness fails

Check the newest `created_at` in each staging table. Static sample data
can be older than the 24-hour warning and 72-hour error thresholds.

## Project structure

```text
airbnb_dbt_standalone/
|-- analyses/                 Compiled-only operational and exploratory SQL
|-- macros/                   Reusable cleaning, incremental, Iceberg, OBT,
|                             operational, and metadata-generation logic
|-- models/
|   |-- sources/              STAGING source definitions and source tests
|   |-- bronze/               Raw current-state incremental Iceberg models
|   |-- silver/               Cleaned incremental Iceberg models
|   |-- control/              PIPELINE_METADATA control model
|   |-- gold/                 Dimensions, facts, OBT, and performance marts
|   \-- demo/                 Optional demonstration view
|-- tests/                    Singular reconciliation and business-rule tests
|-- dbt_project.yml           Project configuration and fallback Gold metadata
\-- README.md                 Main setup and operating guide
```

Generated local directories such as `target/`, `logs/`,
`dbt_packages/`, and `.venv/` should not be committed.

## Definition of a successful deployment

A deployment is complete only when:

- `dbt debug` confirms the intended account, role, warehouse, database,
  and project;
- the control metadata table exists;
- the complete selected build finishes without errors;
- warning-level results are reviewed and accepted;
- blocking tests pass;
- Snowflake row counts and business totals are reconciled;
- expected objects are managed-Iceberg tables, except for the native control
  table and optional demo view;
- generated documentation and lineage are available;
- production changes have been reviewed and approved.

Do not describe this project as successfully deployed based only on
`dbt debug` or `dbt parse`. Those commands prove configuration
and parsing, not successful data transformation.
