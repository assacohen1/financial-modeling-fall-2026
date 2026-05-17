#!/bin/bash
# Render Quarto Financial Model Report
# Usage: ./render_report.sh <output_dir> [ticker] [company_name]

set -e

# Check if quarto is installed
if ! command -v quarto &> /dev/null; then
    echo "ERROR: Quarto is not installed"
    echo "Install with: brew install quarto (macOS) or visit https://quarto.org/docs/get-started/"
    exit 1
fi

# Parse arguments
OUTPUT_DIR="${1:-.}"
TICKER="${2:-TICKER}"
COMPANY_NAME="${3:-Company Name}"

# Resolve absolute path
OUTPUT_DIR=$(cd "$OUTPUT_DIR" && pwd)

echo "======================================"
echo "RENDERING FINANCIAL MODEL REPORT"
echo "======================================"
echo "Output directory: $OUTPUT_DIR"
echo "Ticker: $TICKER"
echo "Company name: $COMPANY_NAME"
echo ""

# Check required files exist
if [ ! -f "$OUTPUT_DIR/statements_historical.parquet" ]; then
    echo "ERROR: statements_historical.parquet not found in $OUTPUT_DIR"
    echo "Run Stage 1 (extraction) first"
    exit 1
fi

if [ ! -f "$OUTPUT_DIR/metadata.json" ]; then
    echo "ERROR: metadata.json not found in $OUTPUT_DIR"
    exit 1
fi

# Load metadata for defaults
if command -v jq &> /dev/null; then
    SIC_CODE=$(jq -r '.sic_code // 0' "$OUTPUT_DIR/metadata.json")
    FYE=$(jq -r '.fiscal_year_end // "2024-12-31"' "$OUTPUT_DIR/metadata.json")
else
    echo "Warning: jq not installed, using defaults"
    SIC_CODE=0
    FYE="2024-12-31"
fi

# Set output file names
PDF_OUTPUT="$OUTPUT_DIR/${TICKER}_financial_model.pdf"
HTML_OUTPUT="$OUTPUT_DIR/${TICKER}_financial_model.html"

echo "Rendering PDF report..."
echo ""

# Render PDF
quarto render src/quarto/report_template.qmd \
    --to pdf \
    --output "$PDF_OUTPUT" \
    -P ticker:"$TICKER" \
    -P output_dir:"$OUTPUT_DIR" \
    -P company_name:"$COMPANY_NAME" \
    -P sic_code:"$SIC_CODE" \
    -P fiscal_year_end:"$FYE"

if [ $? -eq 0 ]; then
    echo ""
    echo "✓ PDF report generated: $PDF_OUTPUT"
    FILE_SIZE=$(du -h "$PDF_OUTPUT" | cut -f1)
    PAGE_COUNT=$(pdfinfo "$PDF_OUTPUT" 2>/dev/null | grep Pages | awk '{print $2}' || echo "N/A")
    echo "  Size: $FILE_SIZE"
    echo "  Pages: $PAGE_COUNT"
else
    echo ""
    echo "✗ PDF rendering failed"
    exit 1
fi

# Optionally render HTML
echo ""
read -p "Render HTML version? (y/N): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "Rendering HTML report..."

    quarto render src/quarto/report_template.qmd \
        --to html \
        --output "$HTML_OUTPUT" \
        -P ticker:"$TICKER" \
        -P output_dir:"$OUTPUT_DIR" \
        -P company_name:"$COMPANY_NAME" \
        -P sic_code:"$SIC_CODE" \
        -P fiscal_year_end:"$FYE"

    if [ $? -eq 0 ]; then
        echo ""
        echo "✓ HTML report generated: $HTML_OUTPUT"
        HTML_SIZE=$(du -h "$HTML_OUTPUT" | cut -f1)
        echo "  Size: $HTML_SIZE"
    else
        echo ""
        echo "✗ HTML rendering failed (PDF still available)"
    fi
fi

echo ""
echo "======================================"
echo "REPORT GENERATION COMPLETE"
echo "======================================"
echo ""
echo "Output files:"
echo "  - $PDF_OUTPUT"
if [ -f "$HTML_OUTPUT" ]; then
    echo "  - $HTML_OUTPUT"
fi
echo ""
echo "To view PDF: open \"$PDF_OUTPUT\""
echo ""
