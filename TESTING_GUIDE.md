# Testing Guide: Phases 1-3

Complete guide for testing the three-statement model implementation with real WRDS data.

---

## Quick Start

**One-command test**:
```bash
./test_implementation.sh
```

This interactive script will:
1. ✅ Check credentials
2. ✅ Verify dependencies
3. ✅ Test WRDS connection
4. ✅ Run Stage 1 (Extract)
5. ✅ Show CP1 for review
6. ✅ Run Stages 2-3 (Schedules & Integrity)
7. ✅ Verify all outputs
8. ✅ Provide summary report

---

## Prerequisites Checklist

Before testing, ensure you have:

### 1. Credentials Configured ✅
```bash
# Option A: Run setup script
./setup_credentials.sh

# Option B: Check if .env exists
ls .env

# Option C: Verify environment variables
echo $WRDS_USERNAME
echo $WRDS_PASSWORD
```

### 2. Python Dependencies ✅
```bash
pip install -r requirements.txt

# Verify installation
python3 -c "import pandas, pyarrow, wrds, yaml; print('✓ All installed')"
```

### 3. R Dependencies ✅
```bash
Rscript -e "install.packages(c('arrow', 'data.table', 'yaml', 'optparse'))"

# Verify installation
Rscript -e "library(arrow); library(data.table); cat('✓ All installed\n')"
```

### 4. Optional: Anthropic API Key (for MD&A extraction)
```bash
export ANTHROPIC_API_KEY="sk-ant-..."
# Or add to .env file
```

---

## Manual Testing Steps

If you prefer step-by-step manual testing:

### Step 1: Test WRDS Connection

```bash
python3 << 'EOF'
import sys
sys.path.append('src/python')

from wrds_client import WRDSClient

print("Testing WRDS connection...")
client = WRDSClient()
print("✓ Connected!")

# Test query
info = client.get_company_info('SM')
print(f"\nCompany: {info['company_name']}")
print(f"CIK: {info['cik']}")
print(f"SIC: {info['sic']}")

client.close()
EOF
```

**Expected output**:
```
Testing WRDS connection...
Loading library list...
✓ Connected!

Company: SM ENERGY CO
CIK: 0000095952
SIC: 1311
```

---

### Step 2: Run Stage 1 (Extract)

```bash
# Run extraction for SM Energy
python3 orchestrator.py SM
```

**Expected behavior**:
- Connects to WRDS
- Fetches Compustat data (5 years by default)
- Maps line items to standardized names
- Fetches latest 10-K from SEC EDGAR
- Extracts MD&A section (if Anthropic API key configured)
- Creates CP1 checkpoint
- **STOPS at CP1** (hard-stop checkpoint)

**Output location**:
```
output/SM/YYYYMMDD_HHMMSS/
├── statements_historical.parquet
├── statements_historical.csv
├── metadata.json
├── period_spine.json
├── md_and_a_extraction.json (if API key configured)
└── checkpoints/
    └── cp1_mapping/
        └── mapping_review.md
```

---

### Step 3: Review CP1 Checkpoint

```bash
# Find latest output directory
OUTPUT_DIR=$(ls -td output/SM/* | head -1)

# View CP1 artifact
cat $OUTPUT_DIR/checkpoints/cp1_mapping/mapping_review.md
```

**What to check**:
1. **Unmapped Items**: Review any Compustat items that couldn't be mapped
   - If critical items unmapped: Add to `config/wrds_item_mapping.yaml`
   - If minor items: Can proceed

2. **LLM-Extracted Flags**: Review one-time charges, impairments, etc.
   - Verify they make sense for the company
   - Check confidence levels (high/medium/low)

3. **Notes & Warnings**: Any data quality issues

**Example CP1 output**:
```markdown
# Stage 1: Mapping Confirmation (CP1)

**Company**: SM ENERGY CO (SM)
**CIK**: 0000095952, **SIC**: 1311
**Periods Retrieved**: 5 years
**Data SHA-256**: `a1b2c3d4...`

## Unmapped Compustat Items

✅ All items successfully mapped.

## LLM-Extracted Flags from MD&A

**2 flags extracted** from latest 10-K MD&A:

### Impairment
- **Description**: Impairment of oil and gas properties
- **Amount**: $150,000,000
- **Period**: FY 2024
- **Confidence**: high
- **Quote**: "...recorded impairment charges of $150 million..."
```

---

### Step 4: Approve CP1 and Continue

```bash
# Approve CP1 and run Stages 2-3
python3 orchestrator.py SM --checkpoint-approve cp1
```

**Expected behavior**:
- ✅ Stage 2: Builds 6 supporting schedules
- ✅ CP2: Soft-pause (5 seconds) showing schedule summary
- ✅ Stage 3: Runs 8 integrity checks
- ✅ CP3: Soft-pause if only WARNs, hard-stop if HALTs

**Stage 2 Output**:
```
Building Working Capital Schedule...
Building Debt Schedule...
Building PP&E Schedule...
Building Intangibles Schedule...
Building Tax Schedule...
Building Equity Schedule...

Stage 2 complete: 6 schedules built
```

**Stage 3 Output**:
```
Period: FY-2024-12-31
  ✓ BS Balance: $0
  ✓ CFS Reconcile: $0
  ✓ Cash Tie: $0
  ✓ NI to RE: $50K
  ✓ Depreciation: $0
  ✓ Interest: $100K

INTEGRITY CHECK SUMMARY
Total Checks:     40
Passed:          38 (95.0%)
Failed:           2
  - HALT:         0
  - WARN:         2

Stage 3 complete: All critical integrity checks passed
```

---

### Step 5: Verify Outputs

```bash
# Navigate to output directory
cd $OUTPUT_DIR

# Check files
ls -lh

# Expected files:
# - statements_historical.parquet
# - statements_historical.csv
# - metadata.json
# - period_spine.json
# - schedules/ (directory)
# - integrity_log.csv
# - checkpoints/ (directory)

# Check schedules
ls -lh schedules/

# Expected:
# - working_capital.parquet + .csv
# - debt.parquet + .csv
# - ppe.parquet + .csv
# - intangibles.parquet + .csv (if company has intangibles)
# - tax.parquet + .csv
# - equity.parquet + .csv

# View integrity results
head -20 integrity_log.csv
```

---

## Analyzing Results

### Statements Data

```bash
# View first 20 rows
head -20 statements_historical.csv

# Count line items
tail -n +2 statements_historical.csv | wc -l

# Check for specific items
grep "revenue" statements_historical.csv
grep "total_assets" statements_historical.csv
grep "cash_from_operations" statements_historical.csv
```

### Schedule Data

```python
import pandas as pd

# Load working capital schedule
wc = pd.read_csv('schedules/working_capital.csv')

# View DSO trend
dso = wc[wc['item_name'] == 'days_sales_outstanding']
print(dso[['period', 'value']])

# View debt schedule
debt = pd.read_csv('schedules/debt.csv')
print(debt[debt['item_category'] == 'debt_balances'])
```

### Integrity Checks

```python
import pandas as pd

# Load integrity log
integrity = pd.read_csv('integrity_log.csv')

# Summary by check
print(integrity.groupby('check')['passed'].value_counts())

# Failed checks only
failed = integrity[~integrity['passed']]
print(failed[['check', 'period', 'residual', 'tolerance', 'severity']])

# HALT failures (critical)
halt_failures = failed[failed['severity'] == 'halt']
if len(halt_failures) > 0:
    print("\n⚠️ CRITICAL FAILURES:")
    print(halt_failures)
else:
    print("\n✅ No critical failures")
```

---

## Expected Results by Ticker

### SM Energy (Oil & Gas E&P)

**Characteristics**:
- High capex intensity
- Commodity-driven revenue
- Debt schedule present
- PP&E schedule detailed
- May have impairments in down years

**Expected**:
- ✅ All core schedules built
- ✅ DSO: 20-40 days (fast collections)
- ✅ DIO: 0-5 days (minimal inventory)
- ✅ Debt/Assets ratio visible
- ⚠️ May have WARN on interest reconcile (capitalized interest)

### PAAS (Mining)

**Characteristics**:
- International operations (FX impacts)
- Asset-heavy (PP&E, intangibles)
- Frequent impairments
- Multiple mine segments

**Expected**:
- ✅ All core schedules built
- ✅ Intangibles schedule present
- ✅ DSO: 10-30 days
- ⚠️ May have FX-related CFS discrepancies
- ⚠️ LLM likely extracts impairments

### AAPL (Large Tech)

**Characteristics**:
- Massive scale (billions)
- Complex equity structure
- SBC significant
- Intangibles (brand value)

**Expected**:
- ✅ All schedules built
- ✅ Very clean integrity checks (SOX compliant)
- ✅ DSO: 20-40 days
- ✅ DIO: 5-10 days (tight inventory management)
- ℹ️ SBC schedule placeholder (needs detailed disclosure)

---

## Troubleshooting

### Issue: "WRDS credentials not found"

**Solution**:
```bash
# Check if .env exists
ls -la .env

# If not, run setup
./setup_credentials.sh

# Or export manually
export WRDS_USERNAME="your_username"
export WRDS_PASSWORD="your_password"
```

### Issue: "Ticker 'XYZ' not found in Compustat"

**Possible causes**:
1. Ticker doesn't exist
2. Ticker recently changed
3. Company not in Compustat coverage

**Solution**:
```bash
# Try searching WRDS directly
python3 << 'EOF'
import sys
sys.path.append('src/python')
from wrds_client import WRDSClient

client = WRDSClient()
# Try alternative ticker or search by company name
client.close()
EOF
```

### Issue: "Integrity check HALT failure"

**Example**:
```
check: bs_balance
period: FY-2024-12-31
passed: False
residual: 5000000  ($5M difference)
likely_source: treasury_stock or accumulated_oci
```

**Solutions**:
1. **Check if item unmapped**: Review CP1 for unmapped items that might be equity components
2. **Add mapping**: If treasury stock or AOCI unmapped, add to `config/wrds_item_mapping.yaml`
3. **Tolerance too strict**: If difference is tiny relative to scale, can adjust in `config/defaults.yaml`

### Issue: "No schedules built"

**Cause**: Missing required line items

**Solution**:
```bash
# Check what line items were extracted
grep "balance_sheet" statements_historical.csv | cut -d',' -f7 | sort -u

# If key items missing (e.g., accounts_receivable, inventory):
# - Check if they're in Compustat data
# - Check if mapping is correct
```

### Issue: "MD&A extraction skipped"

**Cause**: No Anthropic API key configured

**Impact**: Non-critical. Model works without it, just won't have LLM-extracted flags.

**Solution** (optional):
```bash
# Get API key from https://console.anthropic.com/
export ANTHROPIC_API_KEY="sk-ant-..."

# Or add to .env
echo "ANTHROPIC_API_KEY=sk-ant-..." >> .env
```

---

## Success Criteria

Your test is successful if:

✅ **Stage 1**:
- WRDS connection successful
- Data extracted (at least 3 years)
- Statements CSV has 100+ rows
- CP1 artifact created

✅ **Stage 2**:
- At least 4 schedules built (working_capital, debt, ppe, tax minimum)
- Schedule files have data (not empty)
- CP2 artifact created

✅ **Stage 3**:
- Integrity checks run (30+ checks)
- **Zero HALT failures** (critical)
- WARN failures acceptable (review but OK)
- integrity_log.csv created

✅ **Overall**:
- All core files present
- Data looks reasonable (no obvious errors)
- Process completes without crashes

---

## Next Steps After Successful Test

Once testing passes:

1. **Review integrity warnings**: Check `integrity_log.csv` for any WARN failures
2. **Inspect a schedule**: Open a CSV to see the actual data
3. **Try another ticker**: Test with different company characteristics
4. **Ready for Phase 4**: Projection assumptions and forecasting!

---

## Getting Help

If you encounter issues:

1. **Check logs**:
   - `test_stage1.log`
   - `test_stage2-3.log`
   - `output/*/model_run.log`

2. **Common log locations**:
   - WRDS errors: "Failed to connect", "Query failed"
   - Mapping errors: "Unmapped items", "Missing line item"
   - Integrity errors: "Check failed", "HALT"

3. **Debug mode**:
   ```bash
   # Run with verbose logging
   LOG_LEVEL=DEBUG python3 orchestrator.py SM
   ```

4. **Minimal test** (Python only, no R):
   ```bash
   # Test just Stage 1
   python3 orchestrator.py SM
   # Then check outputs manually
   ```

---

## Test Report Template

After testing, document your results:

```markdown
## Test Results: [Ticker] - [Date]

**Ticker**: SM
**Test Date**: 2026-05-15
**Tester**: [Your Name]

### Stage 1 Results
- ✅ WRDS connection: Success
- ✅ Periods extracted: 5 years (2020-2024)
- ✅ Line items: 327 rows
- ✅ Unmapped items: 2 (minor)
- ✅ MD&A flags: 3 extracted

### Stage 2 Results
- ✅ Schedules built: 6/6
- ✅ Working capital: DSO 28d, DIO 3d, DPO 35d
- ✅ Debt: $1.2B total, 4.5% implied rate
- ⚠️ Warning: Single-tranche debt assumption

### Stage 3 Results
- ✅ Total checks: 40
- ✅ Passed: 38 (95%)
- ⚠️ WARN failures: 2 (interest, dividends)
- ✅ HALT failures: 0

### Overall Assessment
✅ **PASS** - Ready for Phase 4

### Notes
- Interest reconcile has 10% variance (likely capitalized interest)
- All critical checks passed
- Data quality excellent
```

---

Ready to test? Run:
```bash
./test_implementation.sh
```
