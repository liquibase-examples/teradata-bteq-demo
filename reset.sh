#!/bin/bash
# Reset script for BTEQ demo environment
# Creates a fresh bteq_demo database and demo user for running demo scenarios

set -e  # Exit on error

# ============================================================================
# Configuration Loading
# ============================================================================
# Loads .env (if present), then applies env-var defaults.
# Override any value by exporting it before invoking the script.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

if [ -f "$ENV_FILE" ]; then
    echo "Loading configuration from: $ENV_FILE"
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
else
    echo "No .env file found at: $ENV_FILE — using shell environment + defaults"
fi

TD_HOST="${TD_HOST:-localhost}"
TD_PORT="${TD_PORT:-1025}"
TD_USER="${TD_USER:-dbc}"
TD_PASSWORD="${TD_PASSWORD:-dbc}"
BTEQ_PATH="${BTEQ_PATH:-/Library/Application Support/teradata/client/20.00/bin/bteq}"

DEMO_USER="${DEMO_USER:-demo_user}"
DEMO_PASSWORD="${DEMO_PASSWORD:-demo_pass}"
DB_NAME="bteq_demo"

echo "======================================"
echo "BTEQ Demo Database Reset"
echo "======================================"
echo "Host: ${TD_HOST}:${TD_PORT}"
echo "Admin User: ${TD_USER}"
echo "Demo User: ${DEMO_USER}"
echo "Database: ${DB_NAME}"
echo "======================================"

# ============================================================================
# Prerequisites Check
# ============================================================================
echo "Checking prerequisites..."

# Check if BTEQ is installed
if [ ! -x "$BTEQ_PATH" ]; then
    echo "ERROR: BTEQ executable not found at: $BTEQ_PATH"
    echo "Please install BTEQ or set BTEQ_PATH environment variable"
    exit 1
fi

echo "BTEQ found: $BTEQ_PATH"

# Test Teradata connection
echo "Testing Teradata connection..."
"$BTEQ_PATH" <<EOF
.LOGON ${TD_HOST}:${TD_PORT}/${TD_USER},${TD_PASSWORD}
.IF ERRORCODE <> 0 THEN .QUIT 2
.LOGOFF
.QUIT 0
EOF

if [ $? -ne 0 ]; then
    echo "ERROR: Cannot connect to Teradata at ${TD_HOST}:${TD_PORT}"
    echo "Please check your connection details and credentials"
    exit 2
fi

echo "Connection successful"

# ============================================================================
# Drop existing database (idempotent)
# ============================================================================
echo "Dropping existing ${DB_NAME} database (if it exists)..."

"$BTEQ_PATH" <<EOF
.LOGON ${TD_HOST}:${TD_PORT}/${TD_USER},${TD_PASSWORD}
DELETE DATABASE ${DB_NAME} ALL;
DROP DATABASE ${DB_NAME};
.IF ERRORCODE = 3802 THEN .GOTO skip_drop_error
.IF ERRORCODE <> 0 THEN .QUIT 3
.LABEL skip_drop_error
.LOGOFF
.QUIT 0
EOF

if [ $? -ne 0 ]; then
    echo "ERROR: Failed to drop database ${DB_NAME}"
    exit 3
fi

# ============================================================================
# Drop existing demo user (idempotent)
# ============================================================================
echo "Dropping existing ${DEMO_USER} user (if exists)..."

"$BTEQ_PATH" <<EOF > /dev/null 2>&1
.LOGON ${TD_HOST}:${TD_PORT}/${TD_USER},${TD_PASSWORD}
DROP USER ${DEMO_USER};
.IF ERRORCODE = 3802 THEN .GOTO skip_drop_user_error
.IF ERRORCODE <> 0 THEN .QUIT 3
.LABEL skip_drop_user_error
.LOGOFF
.QUIT 0
EOF

if [ $? -ne 0 ]; then
    echo "ERROR: Failed to drop user ${DEMO_USER}"
    exit 3
fi

# ============================================================================
# Create demo user
# ============================================================================
echo "Creating demo user ${DEMO_USER}..."

"$BTEQ_PATH" <<EOF
.LOGON ${TD_HOST}:${TD_PORT}/${TD_USER},${TD_PASSWORD}
CREATE USER ${DEMO_USER}
AS PERMANENT = 5e6,
   SPOOL = 5e6,
   PASSWORD = "${DEMO_PASSWORD}",
   DEFAULT DATABASE = ${DB_NAME};
.IF ERRORCODE <> 0 THEN .QUIT 3
.LOGOFF
.QUIT 0
EOF

if [ $? -ne 0 ]; then
    echo "ERROR: Failed to create user ${DEMO_USER}"
    exit 3
fi

# ============================================================================
# Create fresh database
# ============================================================================
echo "Creating fresh ${DB_NAME} database..."

"$BTEQ_PATH" <<EOF
.LOGON ${TD_HOST}:${TD_PORT}/${TD_USER},${TD_PASSWORD}
CREATE DATABASE ${DB_NAME}
AS PERMANENT = 10e6,
   SPOOL = 10e6;
.IF ERRORCODE <> 0 THEN .QUIT 3
.LOGOFF
.QUIT 0
EOF

if [ $? -ne 0 ]; then
    echo "ERROR: Failed to create database ${DB_NAME}"
    exit 3
fi

# ============================================================================
# Grant permissions to demo user
# ============================================================================
echo "Granting permissions to ${DEMO_USER}..."

"$BTEQ_PATH" <<EOF
.LOGON ${TD_HOST}:${TD_PORT}/${TD_USER},${TD_PASSWORD}
GRANT ALL ON ${DB_NAME} TO ${DEMO_USER};
.IF ERRORCODE <> 0 THEN .QUIT 3
GRANT CREATE PROCEDURE ON ${DB_NAME} TO ${DEMO_USER};
.IF ERRORCODE <> 0 THEN .QUIT 3
GRANT EXECUTE PROCEDURE ON ${DB_NAME} TO ${DEMO_USER};
.IF ERRORCODE <> 0 THEN .QUIT 3
GRANT ALL ON ${DB_NAME} TO ${TD_USER};
.IF ERRORCODE <> 0 THEN .QUIT 3
GRANT CREATE PROCEDURE ON ${DB_NAME} TO ${TD_USER};
.IF ERRORCODE <> 0 THEN .QUIT 3
GRANT EXECUTE PROCEDURE ON ${DB_NAME} TO ${TD_USER};
.IF ERRORCODE <> 0 THEN .QUIT 3
.LOGOFF
.QUIT 0
EOF

if [ $? -ne 0 ]; then
    echo "ERROR: Failed to grant permissions to ${DEMO_USER}"
    exit 3
fi

# ============================================================================
# Success
# ============================================================================
echo "======================================"
echo "SUCCESS: ${DB_NAME} database ready"
echo "======================================"
echo ""
echo "Demo credentials:"
echo "  Host: ${TD_HOST}:${TD_PORT}"
echo "  Username: ${DEMO_USER}"
echo "  Password: ${DEMO_PASSWORD}"
echo "  Database: ${DB_NAME}"
echo ""
echo "You can now run any demo scenario:"
echo "  liquibase update --changelog-file=changelogs/scenario-1-macro-output.sql"
echo "  liquibase update --changelog-file=changelogs/scenario-2-query-results.sql"
echo "  liquibase update --changelog-file=changelogs/scenario-3-stored-procedures.sql"
echo "  liquibase update --changelog-file=changelogs/scenario-4-rollback.sql"
echo ""

exit 0
