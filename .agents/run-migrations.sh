#!/bin/bash

# Apply migrations and run tests for PagarBook
set -e

PROJECT_ROOT="d:/pagar_book_clone"
MIGRATIONS_DIR="$PROJECT_ROOT/supabase/migrations"
TESTS_DIR="$PROJECT_ROOT/supabase/tests"
RESULTS_FILE="$PROJECT_ROOT/.agents/test_results.json"

DB_HOST="localhost"
DB_PORT="5432"
DB_USER="pagar_user"
DB_PASSWORD="pagar_test_password"
DB_NAME="pagar_test"

export PGPASSWORD="$DB_PASSWORD"

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

# Results
declare -A results
results[phase]="existing_migrations"
results[migration_phase]="ready_for_leave_payroll"
results[all_tests_pass]="true"
results[migration_errors]=""
results[tests_passed]="0"
results[tests_failed]="0"

echo -e "${CYAN}🚀 Starting migration and test execution...${NC}"
echo ""

# Function to apply migration
apply_migration() {
    local file=$1
    local name=$2
    
    echo -n "  Applying: $(basename $file)... "
    
    if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" \
            -f "$file" > /dev/null 2>&1; then
        echo -e "${GREEN}✓${NC}"
        return 0
    else
        echo -e "${RED}✗${NC}"
        results[migration_errors]="Failed at: $(basename $file)"
        results[all_tests_pass]="false"
        return 1
    fi
}

# Function to run test
run_test() {
    local file=$1
    local name=$2
    
    echo -n "  Running: $name... "
    
    output=$(psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" \
            -f "$file" 2>&1)
    
    if echo "$output" | grep -q "ASSERTION FAILED\|ERROR"; then
        echo -e "${RED}✗${NC}"
        ((results[tests_failed]++))
        results[all_tests_pass]="false"
        return 1
    else
        echo -e "${GREEN}✓${NC}"
        ((results[tests_passed]++))
        return 0
    fi
}

# Check database connection
echo -e "${YELLOW}🔍 Verifying database connection...${NC}"
if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" \
        -c "SELECT version();" > /dev/null 2>&1; then
    echo -e "${GREEN}✓ Database connection successful${NC}"
else
    echo -e "${RED}✗ Cannot connect to database${NC}"
    exit 1
fi
echo ""

# Apply Phase 1 migrations
echo -e "${YELLOW}📦 Applying Phase 1 migrations...${NC}"
apply_migration "$MIGRATIONS_DIR/202611050001_phase1_schema.sql" "phase1_schema" || exit 1
apply_migration "$MIGRATIONS_DIR/202611050002_phase1_commands.sql" "phase1_commands" || exit 1
apply_migration "$MIGRATIONS_DIR/202611050003_phase1_invitations.sql" "phase1_invitations" || exit 1
echo -e "${GREEN}✓ Phase 1 migrations applied${NC}"
echo ""

# Verify Phase 1 tables
echo -e "${YELLOW}🔍 Verifying Phase 1 tables...${NC}"
for table in companies company_memberships branches employees employee_private manager_assignments; do
    if psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME" \
            -c "SELECT COUNT(*) FROM public.$table;" > /dev/null 2>&1; then
        echo "  ✓ $table"
    else
        echo -e "  ${RED}✗ $table${NC}"
        exit 1
    fi
done
echo -e "${GREEN}✓ All Phase 1 tables verified${NC}"
echo ""

# Apply Attendance migrations
echo -e "${YELLOW}📦 Applying Attendance migrations...${NC}"
apply_migration "$MIGRATIONS_DIR/202611170001_attendance_schema.sql" "attendance_schema" || exit 1
apply_migration "$MIGRATIONS_DIR/202611170002_attendance_commands.sql" "attendance_commands" || exit 1
apply_migration "$MIGRATIONS_DIR/202611170003_attendance_queries.sql" "attendance_queries" || exit 1
apply_migration "$MIGRATIONS_DIR/202611170004_attendance_gps.sql" "attendance_gps" || exit 1
echo -e "${GREEN}✓ Attendance migrations applied${NC}"
echo ""

# Apply Attendance Manual migration
echo -e "${YELLOW}📦 Applying Attendance Manual migration...${NC}"
apply_migration "$MIGRATIONS_DIR/202611180001_attendance_manual_sessions.sql" "attendance_manual" || exit 1
echo -e "${GREEN}✓ Attendance Manual migration applied${NC}"
echo ""

# Run test suites
echo -e "${YELLOW}🧪 Running test suites...${NC}"
echo ""
run_test "$TESTS_DIR/phase1_security.sql" "phase1_security"
run_test "$TESTS_DIR/attendance_core.sql" "attendance_core"
run_test "$TESTS_DIR/attendance_edge_cases.sql" "attendance_edge_cases"
run_test "$TESTS_DIR/attendance_gps.sql" "attendance_gps"
run_test "$TESTS_DIR/attendance_manual.sql" "attendance_manual"

echo ""
echo -e "${GREEN}✓ Test execution complete${NC}"
echo ""

# Print summary
echo -e "${CYAN}═══════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}MIGRATION & TEST SUMMARY${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════${NC}"
echo "Phase 1 migrations applied: 3"
echo "Attendance migrations applied: 4"
echo "Attendance Manual migrations applied: 1"
echo "Test suites run: 5"
echo -e "Tests passed: ${GREEN}${results[tests_passed]}${NC}"
echo -e "Tests failed: ${results[tests_failed]}"
echo -e "All tests pass: $([ "${results[all_tests_pass]}" = "true" ] && echo -e "${GREEN}YES ✓${NC}" || echo -e "${RED}NO ✗${NC}")"
echo -e "Migration errors: $([ -z "${results[migration_errors]}" ] && echo -e "${GREEN}NO${NC}" || echo -e "${RED}YES${NC}")"
echo -e "${CYAN}═══════════════════════════════════════════════════════════${NC}"
echo ""

if [ "${results[all_tests_pass]}" = "true" ] && [ -z "${results[migration_errors]}" ]; then
    echo -e "${GREEN}✅ READY FOR LEAVE/PAYROLL MIGRATIONS${NC}"
    exit 0
else
    echo -e "${RED}❌ ISSUES FOUND - SEE DETAILS ABOVE${NC}"
    exit 1
fi
