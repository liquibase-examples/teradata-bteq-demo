# BTEQ Executor Demo

This directory contains demonstration materials for the Liquibase BTEQ Executor extension. The demos showcase key features that differentiate native BTEQ execution from standard JDBC connections.

## Overview

The BTEQ Executor enables Liquibase to capture complete output from Teradata operations that aren't fully supported through JDBC:

- **Macro Execution Output** - Capture complete result sets from `EXEC macro()` statements (PRIMARY feature not available via JDBC)
- **Query Result Streaming** - Unlimited row capture from SELECT queries and zero-row results from MINUS queries
- **Stored Procedure Output** - Capture result sets from CALL statements
- **Error Visibility** - Complete BTEQ error messages and diagnostic information
- **Native BTEQ Commands** - Support for `.IF`, `.LOGON`, `.QUIT` and other BTEQ-specific functionality

## The one-sentence pitch

Standard JDBC hides most of what Teradata tells you — macro output, streamed
query rows, per-statement timing and status. The BTEQ executor runs your
changesets through native BTEQ instead, so Liquibase captures *exactly* what a
DBA would see in a hand-run BTEQ session, and puts it in the deploy log and the
HTML report. Every scenario below is one facet of that same idea.

**The arc of the demo** — the seven scenarios build on one story, so present
them in order:

1. **Scenario 1** — the thing JDBC literally *cannot* do: capture `EXEC macro` output.
2. **Scenario 2** — output *streaming*: unlimited SELECT rows, and zero-row results still captured.
3. **Scenario 3** — a Teradata object JDBC can't create through BTEQ at all (stored procs), handled automatically.
4. **Scenario 5** — the per-statement *status and timing* messages (the compliance-log format).
5. **Scenario 4** — those same messages, proven to survive the *rollback* direction too.
6. **Scenario 6** — LOB/JSON/XML type coverage through BTEQ (a compatibility story, not a differentiator).
7. **Scenario 7** — fail-safe behavior: one error stops the deployment cold.

> Note on ordering: the files are numbered 1–7 and each is self-contained, so
> you *can* run them in any order. The sequence above is the storytelling
> order — 5 before 4 — because "here's the rich log / now watch it also work in
> reverse" lands better than the numeric order.

## Live Demo Script

This section is the literal runbook for presenting the demo. Each block is a
shell command you can copy-paste, followed by what to say while it runs and
what to point at on screen.

### 0. One-time setup (do before the customer joins)

```bash
cd ~/workspace/teradata-bteq-demo
cp .env.example .env       # if .env doesn't already exist
# edit .env and set LIQUIBASE_COMMAND_PASSWORD and TD_PASSWORD to the real values

# Install the Teradata JDBC driver into Liquibase Secure 5.2's lib dir
# (download terajdbc.jar from Teradata first)
cp /path/to/terajdbc.jar "$HOME/.liquibase-versions/secure/5.2.0/internal/lib/"
```

> Talking point: "Everything sensitive lives in `.env`, which is gitignored —
> nothing in this repo carries a real password. The Teradata JDBC driver
> isn't shipped with Liquibase Secure because of Teradata's license terms, so
> you download it once from `downloads.teradata.com` and drop it into
> `$LIQUIBASE_HOME/internal/lib/`. After that, every release of Secure picks
> it up automatically."

### 1. Load the environment and prove the version

```bash
set -a; source .env; set +a
liquibase --version | grep -E "Starting|Teradata"
```

> Talking point: "Sourcing `.env` puts **Liquibase Secure 5.2** on my PATH and
> exports the database password. The version output shows
> `Liquibase Commercial Teradata Extension 5.2.0` — the BTEQ native executor
> is bundled. In 5.1 you had to install a separate extension; in 5.2 it just
> works out of the box."

### 2. Confirm connectivity (JDBC)

```bash
liquibase connect
```

> Talking point: "`liquibase connect` is the 5.x connectivity smoke test. It
> opens a JDBC session to the Teradata server defined in
> `liquibase.properties` and reports the database version. Useful as the first
> thing you run when troubleshooting."

### 3. Reset the demo database

```bash
./reset.sh
```

> Talking point: "This is **idempotent**. It logs in as `dbc`, drops and
> recreates the `bteq_demo` database, recreates `demo_user`, and grants
> permissions. Run it any time you want a clean slate. It uses BTEQ directly
> — not Liquibase — so it also proves your BTEQ client is configured."

### 4. Run the scenarios

Each scenario is self-contained (`CREATE → use → DROP`) and can run
independently in any order after `reset.sh`. Present them in the storytelling
order below (1, 2, 3, 5, 4, 6, 7).

---

#### Scenario 1 — Macro execution output capture *(the headline)*

```bash
liquibase update --changelog-file=changelogs/scenario-1-macro-output.sql
```

**What it demos:** capturing the full result set from `EXEC <macro>`.

**Why it matters:** this is the *one* thing JDBC literally cannot do. Over a
JDBC connection, `EXEC validate_deployment` returns **nothing** — the rows are
dropped on the floor. With `runWith:bteq`, Liquibase captures the complete
result set exactly as a DBA would see it in an interactive BTEQ session. This
is the primary reason customers adopt the executor, so lead with it.

**On screen:** point at the macro's output block — a real two-row result
(`demo_products`, `demo_orders` with their counts) appearing in the deploy log
under `EXEC validate_deployment;`.

**What the changelog does:** creates `demo_products` + `demo_orders`, defines a
`validate_deployment` macro that returns per-table row counts, loads 4 product
rows, `EXEC`s the macro, then cleans up.

**Expected output:**
```
[INFO] Executing changeset: demo:s1-exec-validation-macro
[INFO] Executing with the 'bteq' executor
[INFO] EXEC validate_deployment();
[INFO]
table_name     row_count
-------------  ---------
demo_products          4
demo_orders            0
```

---

#### Scenario 2 — Query result streaming + zero-row MINUS

```bash
liquibase update --changelog-file=changelogs/scenario-2-query-results.sql
```

**What it demos:** SELECT output *streaming* — and, critically, that a
**zero-row** result is still captured.

**How it differs from Scenario 1:** Scenario 1 was about a macro; this is about
ordinary SELECTs. The new idea here is (a) rows stream back with no buffer cap,
and (b) the zero-row case is captured rather than silently swallowed.

**On screen:** show the 10-row inventory SELECT and the GROUP BY aggregate, then
the MINUS changeset finishing cleanly with zero rows.

**Be honest about the MINUS:** the demo query is `demo_inventory MINUS
demo_inventory`, which is self-referential and therefore *always* returns zero
rows. It's illustrating the **mechanism**, not a real check. Frame it as: "In
production this pattern is `SELECT … FROM source MINUS SELECT … FROM backup` —
zero rows proves the backup matches the source. What we're proving here is that
BTEQ actually *captures* the zero-row outcome, so your validation assertion has
something to check against."

**What the changelog does:** creates `demo_inventory`, loads 10 rows, runs a
basic ordered SELECT, a GROUP BY aggregate, and the zero-row MINUS, then cleans
up.

---

#### Scenario 3 — Stored procedures via automatic `.COMPILE FILE`

```bash
# Deploy: creates table, proc v1, calls it, upgrades to v2, calls again, verifies
liquibase update --changelog-file=changelogs/scenario-3-stored-procedures.sql

# Roll back the last 3 changesets — this restores proc v1 via .COMPILE FILE
liquibase rollback-count 3 --changelog-file=changelogs/scenario-3-stored-procedures.sql
```

**What it demos:** BTEQ can't create `BEGIN…END` objects inline (it splits on
semicolons), so the executor **automatically** detects `CREATE/REPLACE
PROCEDURE` DDL, extracts the body to a temporary `.spl` file, and swaps in a
`.COMPILE FILE` command. The changelog author writes plain procedure DDL and
never sees the machinery.

**Lead with the payoff, not the create:** creating a proc is table stakes. The
interesting beat is the **rollback** — the v2 changeset's `--rollback` block
contains the full v1 procedure DDL, and the executor runs *that* through
`.COMPILE FILE` too. So `rollback-count 3` doesn't just delete rows, it
recompiles the earlier version of the procedure. Same auto-extraction, both
directions.

**On screen:** the first call prints `Order inserted`; after the v2 upgrade the
second call prints `Order confirmed`. After `rollback-count 3`, the procedure
is back to v1.

**Expected output:**
```
[INFO] CALL insert_order(101, 'Widget A', 5);
status           order_id  product_name  quantity
---------------  --------  ------------  --------
Order inserted        101  Widget A             5

[INFO] CALL insert_order(102, 'Gadget X', 3);
status            order_id  product_name  quantity
----------------  --------  ------------  --------
Order confirmed        101  Widget A             5
Order confirmed        102  Gadget X             3
```

> Functions and triggers are **not** supported by `.COMPILE FILE` — see
> [Known BTEQ Limitations](#known-bteq-limitations).

---

#### Scenario 5 — Audit-quality logging *(the compliance story)*

```bash
liquibase update --changelog-file=changelogs/scenario-5-audit-logging.sql
```

> Run Scenario 5 **before** Scenario 4 — establish the rich log format on a
> forward deploy first, then show it surviving rollback.

**What it demos:** the per-statement **status and timing metadata** BTEQ emits
around every operation — `*** Table has been created.`, `*** Insert completed.
5 rows added.`, `*** Update completed. 4 rows changed.`, and `*** Total elapsed
time was N seconds.` after each one.

**How it differs from Scenarios 1–2:** those were about result *rows*; this is
about the operational *messages* wrapped around each statement. This is the log
format Teradata DBAs already read from hand-run BTEQ scripts — the pitch is
"Liquibase preserves the exact output you already trust, per statement, not just
one `Changeset ran successfully` line."

**This is the audit/compliance logging scenario** — the requirement is: elapsed
time, DML row counts, DDL status, and query data, all in the log. This scenario
maps one-to-one to that checklist.

**On screen:** contrast with JDBC. JDBC gives you `Changeset ran successfully in
5ms`. BTEQ gives you elapsed time *per SQL statement*, row counts, DDL messages,
and the actual query results.

**Expected output:**
```
*** Table has been created.
*** Total elapsed time was 1 second.

*** Insert completed. 5 rows added.
*** Total elapsed time was 1 second.

*** Update completed. 4 rows changed.
*** Total elapsed time was 1 second.

*** Query completed. 5 rows found. 4 columns returned.
Operation              Records Processed    Status         Date
--------------------  -------------------  ------------  ----------
CUSTOMER_LOAD                      150000  VERIFIED      2026-01-19
...

*** Table has been dropped.
```

---

#### Scenario 4 — The same rich output, during rollback

```bash
# Step 1: deploy all 6 changesets
liquibase update --changelog-file=changelogs/scenario-4-rollback.sql

# Step 2: roll back the last 3 — watch the BTEQ output on the way down
liquibase rollback-count 3 --changelog-file=changelogs/scenario-4-rollback.sql

# Optional Step 3: re-apply and roll everything back
liquibase update --changelog-file=changelogs/scenario-4-rollback.sql
liquibase rollback-count 6 --changelog-file=changelogs/scenario-4-rollback.sql
```

**What it demos:** this is **not** a demo that "rollback works" — ordinary
Liquibase already does that. The point is that the audit-quality output from
Scenario 5 also shows up in the **rollback direction**. JDBC rollback logs a
single `Changeset rolled back successfully`; BTEQ rollback shows `*** Table has
been dropped.`, `*** Delete completed. N rows removed.`, `*** Update completed.
N rows changed.`, and elapsed time — the same DBA-grade detail, in reverse.

**How it differs from Scenario 5:** Scenario 5 = rich output on the way *up*.
Scenario 4 = the identical output on the way *down*. Present them back-to-back
and the story writes itself.

**On screen:** the changelog is built so each of the 6 changesets rolls back
through a *different* BTEQ message type — DROP MACRO, DROP TABLE, ALTER (drop
column), UPDATE, DELETE. Point out that every reversal type gets logged, not
just a generic success line.

**What the changelog does:** creates a tracking table, loads 5 rows, adds a
column, updates categories, builds a summary table, and creates a reporting
macro — a deliberate mix of DDL and DML so rollback exercises every message
type.

> **This scenario does NOT auto-clean up** (so you can experiment with
> rollback). Run `./reset.sh` when you're done.

---

#### Scenario 6 — LOB / JSON / XML column coverage

```bash
liquibase update --changelog-file=changelogs/scenario-6-lob-json-xml.sql
```

**What it demos:** CLOB, JSON, BLOB, and XML columns all work through BTEQ,
including the Teradata-specific syntax each requires.

**Set expectations honestly — this is a *coverage* demo, not a JDBC
differentiator.** Unlike Scenarios 1/2/5, the value here isn't "JDBC can't do
this"; it's "if your changesets touch LOB types, the BTEQ executor handles them,
and here's the correct syntax." Use it when a customer specifically asks about
LOB support; otherwise it's optional.

**The real talking points are the syntax quirks and the size limit:**
- **JSON:** `NEW JSON('{"key":"value"}')` constructor (Teradata 16.20+)
- **BLOB:** hex-literal `'48656C6C6F'XB` notation (that example = "Hello")
- **XML:** string literals auto-parse; query with `XMLSERIALIZE()`, not `CAST()`
- **Size ceiling:** inline string literals are capped at **31,000 characters**.
  For larger LOBs, use JDBC or external files. The scenario also shows
  `.SET largedatamode ON` and `.EXPORT … SAMPLE` for large-CLOB workflows.

**What the changelog does:** creates four tables (one per type), inserts sample
CLOB/JSON/BLOB/XML rows, runs verification SELECTs, demonstrates
`largedatamode` and `EXPORT`, then cleans up.

---

#### Scenario 7 — Fail-safe error handling *(intentional failure)*

```bash
liquibase update --changelog-file=changelogs/scenario-7-maxerror.sql || true
```

**What it demos:** the executor injects `.SET MAXERROR 1` at the top of every
generated script, so the **first** failed statement stops BTEQ dead (return
code 8) — subsequent statements never run.

**Why it matters:** this scenario *intentionally fails*. Changeset 1 succeeds
(creates a log table, inserts a setup row). Changeset 2 has a deliberate syntax
error — a column with no data type — so its `CREATE TABLE` fails and the two
`INSERT`s after it **never execute**. That's the whole point: a failed DDL must
not be followed by DML that assumes it worked. Compliance teams want exactly
this fail-closed behavior, and the complete Teradata error (code 3739,
statement number, column name) is captured in the Liquibase log for diagnosis.

**On screen:** show that Liquibase marks the deployment failed, then note the
two `INSERT`s that never ran. (Optionally query `demo_maxerror_log` afterward to
prove only the setup row exists.)

**Expected output:**
```
*** Failure 3739 The user must give a data type for broken_name.
                Statement# 1, Info =100

 *** Exiting BTEQ...
 *** RC (return code) = 8
```

> **This scenario fails on purpose.** Run `./reset.sh` to clean up before
> re-running.

---

### 5. Show the artifacts

```bash
# Reports land in scratch/ (set by liquibase.reports.path in liquibase.properties)
open "$(ls -1t scratch/Update-report-*.html | head -1)"
```

> Talking point: "Every `liquibase update` in Secure produces a
> self-contained HTML deploy report. Show this to auditors — it has the
> changesets, the BTEQ output, timing, and pass/fail status all in one
> file."

> Reports are written to `scratch/` (see `liquibase.reports.path`) because the
> generated HTML embeds the JDBC URL/host — `scratch/*` is gitignored so those
> artifacts never land in source control.

## Demo Contents

| File | Purpose | Status |
|------|---------|--------|
| [liquibase.properties](liquibase.properties) | Configuration template with all BTEQ executor properties | |
| [reset.sh](reset.sh) | Idempotent script to create fresh `bteq_demo` database | |
| [changelogs/scenario-1-macro-output.sql](changelogs/scenario-1-macro-output.sql) | Demonstrates macro execution output capture | Working |
| [changelogs/scenario-2-query-results.sql](changelogs/scenario-2-query-results.sql) | Demonstrates SELECT streaming and MINUS queries | Working |
| [changelogs/scenario-3-stored-procedures.sql](changelogs/scenario-3-stored-procedures.sql) | Demonstrates stored procedure creation, versioning, and `.COMPILE FILE` in rollback | Working |
| [changelogs/scenario-4-rollback.sql](changelogs/scenario-4-rollback.sql) | Demonstrates audit-quality BTEQ output during rollback (same rich logging as forward deploy) | Working |
| [changelogs/scenario-5-audit-logging.sql](changelogs/scenario-5-audit-logging.sql) | Demonstrates audit-quality logging output (elapsed time, row counts, query results) | Working |
| [changelogs/scenario-6-lob-json-xml.sql](changelogs/scenario-6-lob-json-xml.sql) | Demonstrates CLOB, BLOB, JSON, and XML column support | Working |
| [changelogs/scenario-7-maxerror.sql](changelogs/scenario-7-maxerror.sql) | Demonstrates BTEQ error handling — exits on error, skips subsequent statements | Working |

Each scenario is **self-contained** and can be run independently in any order after running `reset.sh`.

### Known BTEQ Limitations

BTEQ parses semicolons as statement terminators at the client level. Objects with `BEGIN`/`END` blocks (stored procedures, functions, triggers) cannot be created inline. The executor automatically handles **stored procedures** by extracting them to `.spl` files and using `.COMPILE FILE`. Functions and triggers are **not supported** by `.COMPILE FILE` — use JDBC (remove `runWith:bteq`) for those object types.

## Prerequisites

- **Liquibase Secure 5.2+** — bundles the Teradata BTEQ executor
  (`liquibase-commercial-teradata`). Cache locally with
  `~/.liquibase-versions/secure/5.2.0/liquibase` (the included `.env` puts this
  on your PATH).
- `LIQUIBASE_LICENSE_KEY` exported in your shell.
- **BTEQ** — Teradata client (the bundled config points at
  `/Library/Application Support/teradata/client/20.00/bin/bteq`).
- **Teradata Admin Access** — a `dbc`-class user for `reset.sh` to create the
  demo database and user.
- **Teradata JDBC Driver** — not bundled with Liquibase Secure (Teradata
  license terms). Download `terajdbc.jar` from
  [Teradata Downloads](https://downloads.teradata.com/download/connectivity/jdbc-driver)
  and place it in `$LIQUIBASE_HOME/internal/lib/` per the
  [Liquibase Teradata integration guide](https://docs.liquibase.com/secure/integration-guide-5-2/use-native-executors-with-teradata).

## Quick Start

```bash
cp .env.example .env       # then edit .env and fill in the password
set -a; source .env; set +a
./reset.sh                  # (re)creates bteq_demo + demo_user
liquibase update --changelog-file=changelogs/scenario-1-macro-output.sql
```

`.env` carries connection info, the demo password, and prepends Liquibase
Secure 5.2 to `PATH`. Once sourced, `liquibase` invokes 5.2.0.

### 1. Create Demo Environment

Run the reset script to automatically:
- Create a fresh `bteq_demo` database
- Create a `demo_user` with password `demo_pass`
- Grant necessary permissions

```bash
./reset.sh
```

**Environment variable overrides:**

You can customize connection details and credentials via environment variables:

```bash
# Customize Teradata connection (admin credentials to create demo environment)
TD_HOST=my-teradata-server TD_USER=myuser TD_PASSWORD=mypass ./reset.sh

# Customize demo user credentials (for running Liquibase)
DEMO_USER=my_demo_user DEMO_PASSWORD=my_demo_pass ./reset.sh

# Combine both
TD_HOST=my-server TD_USER=dbc TD_PASSWORD=dbc_pass \
DEMO_USER=demo_user DEMO_PASSWORD=demo_pass \
./reset.sh
```

**Default values:**
- Admin: `dbc/dbc` on `localhost:1025`
- Demo user: `demo_user/demo_pass`
- Database: `bteq_demo`

**Note**: You only need admin credentials (dbc) for the reset script. The demos will run as the `demo_user`, which has limited permissions on only the `bteq_demo` database.

### 2. Run Demo Scenarios

The full runbook — with the talk track, expected output, and recommended
presentation order for each scenario — is in
[Live Demo Script → Run the scenarios](#4-run-the-scenarios) above. Each
scenario is self-contained and runs independently, e.g.:

```bash
liquibase update --changelog-file=changelogs/scenario-1-macro-output.sql
```

## Configuration Options

All BTEQ executor properties use the `liquibase.bteq.*` namespace:

| Property | Default | Description |
|----------|---------|-------------|
| `liquibase.bteq.path` | `bteq` (from PATH) | Path to BTEQ executable |
| `liquibase.bteq.timeout` | `-1` (disabled) | Execution timeout in seconds |
| `liquibase.bteq.keep.temp` | `false` | Retain temp scripts for debugging (credentials redacted) |
| `liquibase.bteq.keep.temp.path` | System temp dir | Directory for retained scripts |
| `liquibase.bteq.keep.temp.name` | `bteq-debug` | Filename prefix for retained scripts |
| `liquibase.bteq.args` | (none) | Additional BTEQ command-line arguments |
| `liquibase.bteq.charset` | From JDBC URL | Character set override |
| `liquibase.bteq.logfile` | (none) | BTEQ session log file path |

Configure these in [liquibase.properties](liquibase.properties), via environment variables (`LIQUIBASE_BTEQ_PATH`), or command-line arguments.

## Troubleshooting

### BTEQ not found

**Error**: `ERROR: BTEQ executable not found in PATH`

**Solution**: Install BTEQ and ensure it's in your PATH, or configure `liquibase.bteq.path` in liquibase.properties:
```properties
liquibase.bteq.path=/opt/teradata/client/bin/bteq
```

### Connection errors

**Error**: `ERROR: Cannot connect to Teradata at localhost:1025`

**Solution**: Verify your connection details in liquibase.properties:
- Check hostname/IP address
- Verify DBS_PORT (default Teradata port is 1025)
- Test connectivity: `telnet hostname 1025`

### Authentication failures

**Error**: `*** Logon Failed ***`

**Solutions**:
- Verify username and password are correct
- Check user has necessary permissions (CREATE DATABASE, CREATE TABLE, etc.)

### Database doesn't exist

**Error**: Database `bteq_demo` doesn't exist when running scenarios

**Solution**: Run `./reset.sh` first to create the database and demo user. The scenarios expect an empty `bteq_demo` database with a properly configured demo user.

### Changesets already executed

**Error**: Changesets have already been executed

**Solutions**:
- Run `./reset.sh` to create a fresh database (drops and recreates `bteq_demo`)
- Or manually clear the DATABASECHANGELOG table:
  ```bash
  ./reset.sh  # Simplest approach
  ```

### Permissions errors

**Error**: User lacks necessary permissions

**Solution**: The demo user created by `reset.sh` should have all necessary permissions on the `bteq_demo` database. If you're using custom credentials, ensure the user has:
- CREATE TABLE
- CREATE MACRO
- CREATE PROCEDURE
- DROP TABLE/MACRO/PROCEDURE
- SELECT/INSERT/UPDATE/DELETE on tables in `bteq_demo`

The admin user (default: `dbc`) needs these permissions to run `reset.sh`:
- CREATE DATABASE
- CREATE USER
- GRANT privileges

## JDBC vs BTEQ Comparison

| Feature | JDBC Executor | BTEQ Executor |
|---------|---------------|---------------|
| Macro output capture | ❌ No | ✅ Yes |
| SELECT result capture | ⚠️ Limited (buffers) | ✅ Full (unlimited streaming) |
| MINUS query zero rows | ⚠️ May not capture | ✅ Captures |
| Stored procedure output | ⚠️ Limited | ✅ Full |
| BTEQ commands (`.IF`, `.QUIT`) | ❌ No | ✅ Yes |
| Error diagnostics | ⚠️ JDBC errors only | ✅ Complete BTEQ error messages |
| Authentication methods | ⚠️ Limited | ✅ TD2 (LDAP/Kerberos planned) |

**When to use BTEQ executor**:
- Macro execution (EXEC statements) - **REQUIRED** for output capture
- Backup validation using MINUS queries with zero rows
- Complex stored procedure result sets
- When you need complete BTEQ error messages
- Scripts with native BTEQ commands

**When JDBC is sufficient**:
- Simple DDL (CREATE, ALTER, DROP)
- Simple DML (INSERT, UPDATE, DELETE)
- When you don't need to capture query output

## Next Steps

### Customize for Your Environment

The `reset.sh` script automatically configures liquibase.properties with demo credentials. To customize:

1. **Use environment variables** with reset.sh (recommended):
   ```bash
   TD_HOST=my-server DEMO_USER=my_user DEMO_PASSWORD=my_pass ./reset.sh
   ```

2. **Manually edit liquibase.properties** after running reset.sh:
   - **Connection settings**: Update `url` for your Teradata server
   - **Debug mode**: Set `liquibase.bteq.keep.temp=true` to inspect generated scripts
   - **Timeout**: Set `liquibase.bteq.timeout=300` (5 minutes) if needed

### Create Your Own Scenarios

Use the demo scenarios as templates:

1. Copy a scenario file: `cp changelogs/scenario-1-macro-output.sql changelogs/my-scenario.sql`
2. Modify changesets for your use case
3. Keep the self-contained pattern (CREATE → USE → DROP)
4. Use unique changeset IDs (prefix with your scenario code)
5. Run independently: `liquibase update --changelog-file=changelogs/my-scenario.sql`

### Integration with CI/CD

The BTEQ executor works seamlessly in CI/CD pipelines:

```yaml
# Example GitHub Actions workflow
- name: Deploy to Teradata
  env:
    # Map secrets to Liquibase environment variables
    LIQUIBASE_COMMAND_URL: "jdbc:teradata://${{ secrets.TD_HOST }}/DATABASE=mydb,DBS_PORT=1025"
    LIQUIBASE_COMMAND_USERNAME: ${{ secrets.TD_USER }}
    LIQUIBASE_COMMAND_PASSWORD: ${{ secrets.TD_PASSWORD }}
  run: |
    liquibase update --changelog-file=db/changelog-master.sql
```

### Learn More

- [BTEQ Executor Documentation](../docs/README.md) - Complete reference
- [BTEQ Commands Reference](../docs/bteq/COMMANDS.md) - Native BTEQ command syntax
- [Error Handling Guide](../docs/bteq/ERROR_HANDLING.md) - Error codes and troubleshooting
- [Java Style Guide](../docs/JAVA_STYLE_GUIDE.md) - For contributing to the extension
