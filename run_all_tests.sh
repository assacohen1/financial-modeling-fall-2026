#!/bin/bash
# Run all tests for financial modeling project
# Usage: ./run_all_tests.sh [unit|integration|all]

set -e

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_MODE="${1:-all}"

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}======================================"
echo "FINANCIAL MODEL TEST SUITE"
echo "======================================"
echo -e "Mode: ${TEST_MODE}"
echo -e "Project root: ${PROJECT_ROOT}${NC}"
echo ""

# Function: Print section header
print_section() {
    echo ""
    echo -e "${BLUE}$1${NC}"
    echo "--------------------------------------"
}

# Function: Run command and track result
run_test() {
    local test_name=$1
    shift
    local cmd="$@"

    echo -n "Running ${test_name}... "

    if eval "$cmd" > /dev/null 2>&1; then
        echo -e "${GREEN}✓ PASS${NC}"
        return 0
    else
        echo -e "${RED}✗ FAIL${NC}"
        return 1
    fi
}

# Track results
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

# ==========================================
# Unit Tests
# ==========================================

if [ "$TEST_MODE" = "unit" ] || [ "$TEST_MODE" = "all" ]; then
    print_section "Unit Tests"

    cd "$PROJECT_ROOT"

    # Python unit tests
    if [ -f "tests/test_projection_methods.py" ]; then
        ((TESTS_RUN++))
        if run_test "Python unit tests" python3 tests/test_projection_methods.py; then
            ((TESTS_PASSED++))
        else
            ((TESTS_FAILED++))
        fi
    fi

    # R unit tests (if implemented)
    if [ -f "tests/test_wacc.R" ]; then
        ((TESTS_RUN++))
        if run_test "R WACC tests" Rscript tests/test_wacc.R; then
            ((TESTS_PASSED++))
        else
            ((TESTS_FAILED++))
        fi
    fi
fi

# ==========================================
# Integration Tests
# ==========================================

if [ "$TEST_MODE" = "integration" ] || [ "$TEST_MODE" = "all" ]; then
    print_section "Integration Tests"

    # SM Energy reference case
    if [ -f "examples/sm_energy/run_test.sh" ]; then
        echo ""
        echo -e "${BLUE}Running SM Energy reference case...${NC}"

        ((TESTS_RUN++))
        if bash examples/sm_energy/run_test.sh cached; then
            ((TESTS_PASSED++))
            echo -e "${GREEN}✓ SM Energy test PASSED${NC}"
        else
            ((TESTS_FAILED++))
            echo -e "${RED}✗ SM Energy test FAILED${NC}"
        fi
    else
        echo "SM Energy test not found (skipping)"
    fi

    # PAAS validation case
    if [ -f "examples/paas/run_test.sh" ]; then
        echo ""
        echo -e "${BLUE}Running PAAS validation case...${NC}"

        ((TESTS_RUN++))
        if bash examples/paas/run_test.sh cached; then
            ((TESTS_PASSED++))
            echo -e "${GREEN}✓ PAAS test PASSED${NC}"
        else
            ((TESTS_FAILED++))
            echo -e "${RED}✗ PAAS test FAILED${NC}"
        fi
    else
        echo "PAAS test not found (skipping)"
    fi
fi

# ==========================================
# Summary
# ==========================================

echo ""
echo -e "${BLUE}======================================"
echo "TEST SUMMARY"
echo "======================================"
echo -e "Tests run:    ${TESTS_RUN}"
echo -e "Tests passed: ${GREEN}${TESTS_PASSED}${NC}"
echo -e "Tests failed: ${RED}${TESTS_FAILED}${NC}"

if [ $TESTS_FAILED -eq 0 ]; then
    echo ""
    echo -e "${GREEN}✓ ALL TESTS PASSED${NC}"
    echo -e "======================================${NC}"
    exit 0
else
    echo ""
    echo -e "${RED}✗ SOME TESTS FAILED${NC}"
    echo -e "======================================${NC}"
    exit 1
fi
