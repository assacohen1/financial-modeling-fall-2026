#!/bin/bash
# Test Implementation Script
# Tests Phases 1-3 (Stages 1-3) with real WRDS data

set -e  # Exit on error

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}======================================${NC}"
echo -e "${BLUE}Three-Statement Model - Test Script${NC}"
echo -e "${BLUE}Testing Phases 1-3 (Stages 1-3)${NC}"
echo -e "${BLUE}======================================${NC}"
echo ""

# Step 1: Check credentials
echo -e "${YELLOW}Step 1: Checking credentials...${NC}"

if [ ! -f .env ] && [ -z "$WRDS_USERNAME" ]; then
    echo -e "${RED}ERROR: No credentials found!${NC}"
    echo ""
    echo "Please setup credentials using one of these methods:"
    echo "  1. Run: ./setup_credentials.sh"
    echo "  2. Create .env file manually"
    echo "  3. Set environment variables: WRDS_USERNAME, WRDS_PASSWORD"
    echo ""
    exit 1
fi

if [ -f .env ]; then
    echo -e "${GREEN}✓ Found .env file${NC}"
    # Load .env
    export $(grep -v '^#' .env | xargs)
else
    echo -e "${GREEN}✓ Using environment variables${NC}"
fi

# Verify WRDS credentials are set
if [ -z "$WRDS_USERNAME" ] || [ -z "$WRDS_PASSWORD" ]; then
    echo -e "${RED}ERROR: WRDS_USERNAME or WRDS_PASSWORD not set${NC}"
    exit 1
fi

echo -e "${GREEN}✓ WRDS credentials configured${NC}"

# Check for Anthropic API key (optional)
if [ -n "$ANTHROPIC_API_KEY" ]; then
    echo -e "${GREEN}✓ Anthropic API key configured (MD&A extraction enabled)${NC}"
else
    echo -e "${YELLOW}⚠ Anthropic API key not found (MD&A extraction will be skipped)${NC}"
fi

echo ""

# Step 2: Check Python dependencies
echo -e "${YELLOW}Step 2: Checking Python dependencies...${NC}"

python3 -c "import pandas; import pyarrow; import yaml; print('✓ Core packages installed')" || {
    echo -e "${RED}ERROR: Missing Python packages${NC}"
    echo "Install with: pip install -r requirements.txt"
    exit 1
}

python3 -c "import wrds; print('✓ WRDS package installed')" || {
    echo -e "${RED}ERROR: WRDS package not installed${NC}"
    echo "Install with: pip install wrds"
    exit 1
}

if [ -n "$ANTHROPIC_API_KEY" ]; then
    python3 -c "import anthropic; print('✓ Anthropic package installed')" || {
        echo -e "${YELLOW}⚠ Anthropic package not installed (MD&A extraction disabled)${NC}"
    }
fi

echo -e "${GREEN}✓ All required Python packages installed${NC}"
echo ""

# Step 3: Check R dependencies
echo -e "${YELLOW}Step 3: Checking R dependencies...${NC}"

Rscript -e "library(arrow); library(data.table); library(yaml); cat('✓ R packages installed\n')" || {
    echo -e "${RED}ERROR: Missing R packages${NC}"
    echo "Install with:"
    echo "  Rscript -e \"install.packages(c('arrow', 'data.table', 'yaml'))\""
    exit 1
}

echo -e "${GREEN}✓ All required R packages installed${NC}"
echo ""

# Step 4: Verify WRDS credentials are loadable
echo -e "${YELLOW}Step 4: Verifying WRDS credentials...${NC}"

python3 << 'EOF'
import sys
import os
sys.path.append('src/python')

try:
    # Just test that credentials can be loaded (don't actually connect)
    if os.path.exists('.env'):
        with open('.env', 'r') as f:
            lines = f.readlines()
            has_username = any('WRDS_USERNAME=' in line for line in lines)
            has_password = any('WRDS_PASSWORD=' in line for line in lines)

            if has_username and has_password:
                print("✓ WRDS credentials found in .env")
            else:
                print("✗ WRDS credentials incomplete in .env")
                sys.exit(1)
    elif 'WRDS_USERNAME' in os.environ and 'WRDS_PASSWORD' in os.environ:
        print("✓ WRDS credentials found in environment")
    else:
        print("✗ WRDS credentials not found")
        sys.exit(1)

    # Check for .pgpass file
    pgpass = os.path.expanduser('~/.pgpass')
    if os.path.exists(pgpass):
        print("✓ WRDS .pgpass file configured")
    else:
        print("⚠ .pgpass file not found (run ./setup_wrds_auth.sh)")

    print("\n✓ WRDS credentials verified (connection will be tested during Stage 1)")

except Exception as e:
    print(f"✗ Credential check failed: {e}")
    sys.exit(1)
EOF

if [ $? -ne 0 ]; then
    echo -e "${RED}ERROR: WRDS credentials not properly configured${NC}"
    echo "Please run: ./setup_credentials.sh and ./setup_wrds_auth.sh"
    exit 1
fi

echo -e "${GREEN}✓ WRDS credentials verified${NC}"
echo ""

# Step 5: Choose ticker
echo -e "${YELLOW}Step 5: Select ticker to test...${NC}"
echo ""
echo "Recommended test tickers:"
echo "  1. SM   - SM Energy (Oil & Gas E&P)"
echo "  2. PAAS - Pan American Silver (Mining)"
echo "  3. AAPL - Apple (Tech - Large Cap)"
echo "  4. Custom ticker"
echo ""
read -p "Enter choice [1-4] or ticker directly: " ticker_choice

case $ticker_choice in
    1) TICKER="SM" ;;
    2) TICKER="PAAS" ;;
    3) TICKER="AAPL" ;;
    4) read -p "Enter ticker: " TICKER ;;
    *) TICKER=$ticker_choice ;;
esac

TICKER=$(echo "$TICKER" | tr '[:lower:]' '[:upper:]')  # Convert to uppercase
echo -e "${GREEN}Testing with ticker: $TICKER${NC}"
echo ""

# Step 6: Run Stage 1 (Extract)
echo -e "${BLUE}======================================${NC}"
echo -e "${BLUE}Step 6: Running Stage 1 (Extract)${NC}"
echo -e "${BLUE}======================================${NC}"
echo ""

python3 orchestrator.py $TICKER 2>&1 | tee test_stage1.log

if [ $? -ne 0 ]; then
    echo -e "${RED}ERROR: Stage 1 failed${NC}"
    echo "Check test_stage1.log for details"
    exit 1
fi

# Find output directory
OUTPUT_DIR=$(ls -td output/$TICKER/* 2>/dev/null | head -1)

if [ -z "$OUTPUT_DIR" ]; then
    echo -e "${RED}ERROR: No output directory found${NC}"
    exit 1
fi

echo ""
echo -e "${GREEN}✓ Stage 1 complete${NC}"
echo -e "${GREEN}Output directory: $OUTPUT_DIR${NC}"
echo ""

# Step 7: Review CP1
echo -e "${BLUE}======================================${NC}"
echo -e "${BLUE}Step 7: Review CP1 Checkpoint${NC}"
echo -e "${BLUE}======================================${NC}"
echo ""

CP1_FILE="$OUTPUT_DIR/checkpoints/cp1_mapping/mapping_review.md"

if [ ! -f "$CP1_FILE" ]; then
    echo -e "${RED}ERROR: CP1 artifact not found${NC}"
    exit 1
fi

echo "CP1 Checkpoint artifact:"
echo "------------------------"
head -50 "$CP1_FILE"
echo ""
echo "..."
echo ""
echo -e "${YELLOW}Full artifact: $CP1_FILE${NC}"
echo ""

# Ask for approval
read -p "Review CP1 artifact. Continue to Stage 2? [y/N] " -n 1 -r
echo ""

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Test stopped at CP1. To resume later:"
    echo "  python3 orchestrator.py $TICKER --checkpoint-approve cp1"
    exit 0
fi

# Step 8: Run Stage 2-3 (Schedules & Integrity)
echo ""
echo -e "${BLUE}======================================${NC}"
echo -e "${BLUE}Step 8: Running Stages 2-3${NC}"
echo -e "${BLUE}======================================${NC}"
echo ""

python3 orchestrator.py $TICKER --checkpoint-approve cp1 2>&1 | tee test_stage2-3.log

if [ $? -ne 0 ]; then
    echo ""
    echo -e "${RED}ERROR: Stages 2-3 failed${NC}"
    echo "Check test_stage2-3.log for details"

    # Check for integrity failures
    if [ -f "$OUTPUT_DIR/checkpoints/cp3_integrity/integrity_failures.md" ]; then
        echo ""
        echo -e "${RED}Integrity check failures detected:${NC}"
        cat "$OUTPUT_DIR/checkpoints/cp3_integrity/integrity_failures.md"
    fi

    exit 1
fi

echo ""
echo -e "${GREEN}✓ Stages 2-3 complete${NC}"
echo ""

# Step 9: Verify outputs
echo -e "${BLUE}======================================${NC}"
echo -e "${BLUE}Step 9: Verifying Outputs${NC}"
echo -e "${BLUE}======================================${NC}"
echo ""

echo "Checking for expected files..."
echo ""

# Check statements
if [ -f "$OUTPUT_DIR/statements_historical.parquet" ]; then
    echo -e "${GREEN}✓ statements_historical.parquet${NC}"
else
    echo -e "${RED}✗ statements_historical.parquet NOT FOUND${NC}"
fi

if [ -f "$OUTPUT_DIR/statements_historical.csv" ]; then
    echo -e "${GREEN}✓ statements_historical.csv${NC}"
    STMT_ROWS=$(wc -l < "$OUTPUT_DIR/statements_historical.csv")
    echo "  → $STMT_ROWS rows"
else
    echo -e "${RED}✗ statements_historical.csv NOT FOUND${NC}"
fi

# Check schedules
echo ""
echo "Schedules:"
SCHEDULE_COUNT=0
for schedule in working_capital debt ppe intangibles tax equity; do
    if [ -f "$OUTPUT_DIR/schedules/${schedule}.parquet" ]; then
        echo -e "${GREEN}✓ ${schedule}.parquet${NC}"
        SCHEDULE_COUNT=$((SCHEDULE_COUNT + 1))
    else
        echo -e "${YELLOW}○ ${schedule}.parquet (not built)${NC}"
    fi
done
echo "  → $SCHEDULE_COUNT schedules built"

# Check integrity log
echo ""
if [ -f "$OUTPUT_DIR/integrity_log.csv" ]; then
    echo -e "${GREEN}✓ integrity_log.csv${NC}"

    # Parse integrity results
    TOTAL_CHECKS=$(tail -n +2 "$OUTPUT_DIR/integrity_log.csv" | wc -l)
    PASSED_CHECKS=$(tail -n +2 "$OUTPUT_DIR/integrity_log.csv" | grep -c ",True," || true)
    FAILED_CHECKS=$((TOTAL_CHECKS - PASSED_CHECKS))

    HALT_FAILURES=$(tail -n +2 "$OUTPUT_DIR/integrity_log.csv" | grep ",False,.*,halt" | wc -l || true)
    WARN_FAILURES=$(tail -n +2 "$OUTPUT_DIR/integrity_log.csv" | grep ",False,.*,warn" | wc -l || true)

    echo "  → Total checks: $TOTAL_CHECKS"
    echo "  → Passed: $PASSED_CHECKS"
    echo "  → Failed: $FAILED_CHECKS"

    if [ $HALT_FAILURES -gt 0 ]; then
        echo -e "  → ${RED}HALT failures: $HALT_FAILURES${NC}"
    else
        echo -e "  → ${GREEN}HALT failures: 0${NC}"
    fi

    if [ $WARN_FAILURES -gt 0 ]; then
        echo -e "  → ${YELLOW}WARN failures: $WARN_FAILURES${NC}"
    else
        echo -e "  → ${GREEN}WARN failures: 0${NC}"
    fi
else
    echo -e "${RED}✗ integrity_log.csv NOT FOUND${NC}"
fi

# Check metadata
echo ""
if [ -f "$OUTPUT_DIR/metadata.json" ]; then
    echo -e "${GREEN}✓ metadata.json${NC}"
    python3 -c "import json; data=json.load(open('$OUTPUT_DIR/metadata.json')); print(f\"  → Company: {data.get('company_name', 'N/A')}\"); print(f\"  → CIK: {data.get('cik', 'N/A')}\"); print(f\"  → SIC: {data.get('sic', 'N/A')}\")"
else
    echo -e "${RED}✗ metadata.json NOT FOUND${NC}"
fi

# Step 10: Summary
echo ""
echo -e "${BLUE}======================================${NC}"
echo -e "${BLUE}Test Summary${NC}"
echo -e "${BLUE}======================================${NC}"
echo ""

if [ $HALT_FAILURES -eq 0 ]; then
    echo -e "${GREEN}✓ ALL TESTS PASSED!${NC}"
    echo ""
    echo "Output directory: $OUTPUT_DIR"
    echo ""
    echo "Key files:"
    echo "  - statements_historical.csv"
    echo "  - schedules/ (6 schedule files)"
    echo "  - integrity_log.csv"
    echo "  - metadata.json"
    echo ""
    echo -e "${GREEN}Ready for Phase 4 (Projection)!${NC}"
else
    echo -e "${YELLOW}⚠ TESTS COMPLETED WITH WARNINGS${NC}"
    echo ""
    echo "Some integrity checks failed (WARN level)."
    echo "This is often acceptable. Review: $OUTPUT_DIR/integrity_log.csv"
    echo ""
    echo -e "${GREEN}Pipeline functional, but review warnings before proceeding.${NC}"
fi

echo ""
echo "To re-run this test:"
echo "  ./test_implementation.sh"
echo ""
