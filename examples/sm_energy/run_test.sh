#!/bin/bash
# SM Energy Reference Case Test Runner
# Usage: ./run_test.sh [full|cached|compare]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEST_NAME="sm_energy"
TICKER="SM"

# Generate timestamp for output directory
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
OUTPUT_DIR="/tmp/${TEST_NAME}_${TIMESTAMP}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Parse mode
MODE="${1:-full}"

echo -e "${BLUE}======================================"
echo "SM ENERGY REFERENCE CASE TEST"
echo "======================================"
echo -e "Mode: ${MODE}"
echo -e "Project root: ${PROJECT_ROOT}"
echo -e "Output dir: ${OUTPUT_DIR}${NC}"
echo ""

# Function: Print colored message
print_status() {
    local status=$1
    local message=$2

    case $status in
        "info")
            echo -e "${BLUE}[INFO]${NC} $message"
            ;;
        "success")
            echo -e "${GREEN}[✓]${NC} $message"
            ;;
        "warning")
            echo -e "${YELLOW}[!]${NC} $message"
            ;;
        "error")
            echo -e "${RED}[✗]${NC} $message"
            ;;
    esac
}

# Function: Run comparison
run_comparison() {
    local actual_dir=$1
    local expected_dir=$2

    print_status "info" "Running regression comparison..."

    python3 "$PROJECT_ROOT/tests/compare_outputs.py" \
        --expected "$expected_dir" \
        --actual "$actual_dir" \
        --tolerance-pct 0.001 \
        --tolerance-abs 1000000 \
        --output "$actual_dir/comparison_report.txt"

    if [ $? -eq 0 ]; then
        print_status "success" "Outputs match expected within tolerance"
        return 0
    else
        print_status "error" "Outputs differ from expected"
        print_status "info" "See $actual_dir/comparison_report.txt for details"
        return 1
    fi
}

# Function: Full pipeline
run_full_pipeline() {
    print_status "info" "Running full pipeline with WRDS data..."

    # Check WRDS credentials
    if [ -z "$WRDS_USERNAME" ]; then
        print_status "warning" "WRDS_USERNAME not set, checking config..."

        if [ ! -f "$HOME/.wrds_credentials" ]; then
            print_status "error" "WRDS credentials not found"
            print_status "info" "Set WRDS_USERNAME and WRDS_PASSWORD environment variables"
            print_status "info" "Or create ~/.wrds_credentials file"
            exit 1
        fi
    fi

    # Create output directory
    mkdir -p "$OUTPUT_DIR"

    # Copy config
    cp "$SCRIPT_DIR/inputs/config.yaml" "$OUTPUT_DIR/config.yaml"

    # Run orchestrator
    cd "$PROJECT_ROOT"

    print_status "info" "Stage 1: Extraction..."
    python3 orchestrator.py \
        --ticker "$TICKER" \
        --output-dir "$OUTPUT_DIR" \
        --config "$OUTPUT_DIR/config.yaml" \
        --stage extract \
        --checkpoint-approve cp1

    print_status "info" "Stage 2: Schedules..."
    python3 orchestrator.py \
        --ticker "$TICKER" \
        --output-dir "$OUTPUT_DIR" \
        --stage schedules

    print_status "info" "Stage 3: Integrity checks..."
    Rscript src/r/stage3_integrity.R "$OUTPUT_DIR"

    print_status "info" "Stage 4: Assumptions..."
    Rscript src/r/stage4_assumptions.R "$OUTPUT_DIR"

    # Auto-approve CP4 for testing
    print_status "info" "Stage 5: Projection & Valuation..."
    python3 orchestrator.py \
        --ticker "$TICKER" \
        --output-dir "$OUTPUT_DIR" \
        --stage project \
        --checkpoint-approve cp4

    print_status "info" "Stage 6: Report generation..."
    ./render_report.sh "$OUTPUT_DIR" "$TICKER" "SM Energy Company"

    print_status "success" "Full pipeline completed"
    echo ""

    # Save outputs for caching
    if [ -f "$OUTPUT_DIR/statements_historical.parquet" ]; then
        print_status "info" "Saving cached data for future tests..."
        mkdir -p "$SCRIPT_DIR/cached_data"
        # Copy key files to cached_data
        cp "$OUTPUT_DIR/metadata.json" "$SCRIPT_DIR/cached_data/"
        print_status "success" "Cached data saved"
    fi
}

# Function: Cached data pipeline
run_cached_pipeline() {
    print_status "info" "Running pipeline with cached data..."

    # Check if cached data exists
    if [ ! -f "$SCRIPT_DIR/cached_data/metadata.json" ]; then
        print_status "error" "Cached data not found"
        print_status "info" "Run with 'full' mode first to generate cached data"
        exit 1
    fi

    # Create output directory
    mkdir -p "$OUTPUT_DIR"

    # Copy cached data
    print_status "info" "Loading cached WRDS data..."
    cp -r "$SCRIPT_DIR/cached_data/"* "$OUTPUT_DIR/"

    # Copy config
    cp "$SCRIPT_DIR/inputs/config.yaml" "$OUTPUT_DIR/config.yaml"

    # Run stages 2-6 (skip extraction)
    cd "$PROJECT_ROOT"

    print_status "info" "Stage 2: Schedules..."
    python3 orchestrator.py \
        --ticker "$TICKER" \
        --output-dir "$OUTPUT_DIR" \
        --stage schedules

    print_status "info" "Stage 3: Integrity checks..."
    Rscript src/r/stage3_integrity.R "$OUTPUT_DIR"

    print_status "info" "Stage 4: Assumptions..."
    Rscript src/r/stage4_assumptions.R "$OUTPUT_DIR"

    print_status "info" "Stage 5: Projection & Valuation..."
    python3 orchestrator.py \
        --ticker "$TICKER" \
        --output-dir "$OUTPUT_DIR" \
        --stage project \
        --checkpoint-approve cp4

    print_status "info" "Stage 6: Report generation..."
    ./render_report.sh "$OUTPUT_DIR" "$TICKER" "SM Energy Company"

    print_status "success" "Cached pipeline completed"
    echo ""
}

# Function: Compare only
run_compare_only() {
    print_status "info" "Comparison mode: comparing existing outputs..."

    # Find most recent output directory
    LATEST_OUTPUT=$(ls -td /tmp/${TEST_NAME}_* 2>/dev/null | head -1)

    if [ -z "$LATEST_OUTPUT" ]; then
        print_status "error" "No existing output found in /tmp/"
        print_status "info" "Run with 'full' or 'cached' mode first"
        exit 1
    fi

    print_status "info" "Using outputs from: $LATEST_OUTPUT"

    if [ ! -d "$SCRIPT_DIR/expected_outputs" ]; then
        print_status "warning" "Expected outputs not found"
        print_status "info" "This appears to be the first run"
        print_status "info" "To save as expected outputs:"
        echo "  cp -r $LATEST_OUTPUT/* $SCRIPT_DIR/expected_outputs/"
        exit 0
    fi

    run_comparison "$LATEST_OUTPUT" "$SCRIPT_DIR/expected_outputs"
    exit $?
}

# Main execution
case $MODE in
    "full")
        run_full_pipeline
        COMPARISON_DIR="$OUTPUT_DIR"
        ;;

    "cached")
        run_cached_pipeline
        COMPARISON_DIR="$OUTPUT_DIR"
        ;;

    "compare")
        run_compare_only
        exit $?
        ;;

    *)
        print_status "error" "Unknown mode: $MODE"
        echo "Usage: $0 [full|cached|compare]"
        echo ""
        echo "Modes:"
        echo "  full    - Run complete pipeline with WRDS data extraction"
        echo "  cached  - Run pipeline with cached WRDS data (no API calls)"
        echo "  compare - Compare most recent outputs to expected outputs"
        exit 1
        ;;
esac

# Run comparison if expected outputs exist
if [ -d "$SCRIPT_DIR/expected_outputs" ]; then
    echo ""
    print_status "info" "Expected outputs found, running comparison..."

    if run_comparison "$COMPARISON_DIR" "$SCRIPT_DIR/expected_outputs"; then
        print_status "success" "✓ TEST PASSED: Outputs match expected"
        exit 0
    else
        print_status "error" "✗ TEST FAILED: Outputs differ from expected"
        print_status "info" "Review comparison report: $COMPARISON_DIR/comparison_report.txt"
        exit 1
    fi
else
    print_status "warning" "No expected outputs found (first run)"
    print_status "info" "To save current outputs as expected:"
    echo ""
    echo "  mkdir -p $SCRIPT_DIR/expected_outputs"
    echo "  cp $OUTPUT_DIR/*.csv $SCRIPT_DIR/expected_outputs/"
    echo "  cp $OUTPUT_DIR/*.json $SCRIPT_DIR/expected_outputs/"
    echo "  cp $OUTPUT_DIR/*.parquet $SCRIPT_DIR/expected_outputs/"
    echo "  cp $OUTPUT_DIR/*.pdf $SCRIPT_DIR/expected_outputs/"
    echo ""
    print_status "info" "Then commit to git"
    exit 0
fi
