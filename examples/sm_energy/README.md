# SM Energy Reference Case

## Overview

Primary reference case for validating the three-statement financial model skill.

**Company**: SM Energy Company
**Ticker**: SM
**SIC Code**: 1311 (Crude Petroleum & Natural Gas)
**Industry**: Oil & Gas Exploration & Production
**Fiscal Year End**: December 31

## Why SM Energy?

SM Energy was selected as the primary reference case for several reasons:

1. **Industry Characteristics**:
   - O&G E&P company tests commodity-driven margins
   - High capex intensity tests capital expenditure modeling
   - Cyclical business tests projection method robustness

2. **Data Complexity**:
   - Non-trivial PP&E schedule (depletion, asset retirement obligations)
   - Complex debt schedule (multiple tranches, credit facility)
   - Working capital volatility (commodity price driven)

3. **Data Availability**:
   - Full Compustat/WRDS coverage
   - Regular 10-K filings with detailed MD&A
   - Public company with market price for valuation validation

## Test Case Structure

```
sm_energy/
├── README.md                      # This file
├── inputs/
│   └── config.yaml                # Optional configuration overrides
├── expected_outputs/
│   ├── statements_historical.csv
│   ├── statements_historical.parquet
│   ├── schedule_*.csv             # 6 supporting schedules
│   ├── integrity_log.csv
│   ├── assumption_sheet.csv
│   ├── projected_statements.csv
│   ├── wacc_calculation.json
│   ├── valuation.json
│   ├── sensitivity_analysis.json
│   ├── SM_financial_model.pdf
│   └── run_manifest.json
├── cached_data/
│   └── wrds_query_result.json     # Cached WRDS response for testing
└── run_test.sh                    # Automated test runner
```

## Running the Test

### Full Pipeline (Requires WRDS Access)

```bash
# From project root
./examples/sm_energy/run_test.sh full

# This will:
# 1. Extract data from WRDS/Compustat for SM Energy (2019-2024)
# 2. Build supporting schedules
# 3. Run integrity checks
# 4. Generate projection assumptions
# 5. Project financials (5 years)
# 6. Calculate WACC and run DCF valuation
# 7. Generate sensitivity analysis
# 8. Render PDF report
# 9. Compare outputs to expected results
```

### Cached Data Test (No WRDS Required)

```bash
# Use cached WRDS data for testing
./examples/sm_energy/run_test.sh cached

# This will:
# 1. Load cached WRDS query result
# 2. Run full pipeline from cached data
# 3. Compare outputs to expected results
```

### Regression Test Only

```bash
# Compare existing outputs to expected
./examples/sm_energy/run_test.sh compare

# This will:
# 1. Load outputs from last run
# 2. Compare to expected_outputs/
# 3. Generate diff report
# 4. Exit 0 if match within tolerance, 1 if differences found
```

## Expected Behavior

### Stage 1: Extraction
- Query Compustat for SM (gvkey: XXXXX)
- Extract 5 years historical (2019-2024)
- Map ~60 Compustat items to standardized names
- Fetch 10-K for MD&A analysis
- LLM extraction should flag:
  - Asset impairments (commodity downturn)
  - Restructuring charges
  - Hedging gains/losses

### Stage 2: Schedules
- **Working Capital**:
  - DSO: ~30-45 days (O&G typically low receivables)
  - DIO: ~5-10 days (low inventory)
  - DPO: ~45-60 days
- **Debt**: Multiple tranches (revolving credit facility + term loans)
- **PP&E**: Large balance with depletion (not depreciation)

### Stage 3: Integrity Checks
All 8 checks should PASS with residuals <0.1% of totals:
- BS Balance: Pass (within $1M or 0.1% of assets)
- CFS Reconcile: Pass
- Cash Tie: Pass
- NI→RE Flow: Pass
- Depreciation: Pass (D&A from schedule matches CFS)
- SBC, Dividends, Interest: Pass (WARN acceptable)

### Stage 4: Assumptions
- **Revenue**: Projected using `growth_rate` method
  - Historical CAGR should be volatile (commodity-driven)
  - Projection may taper to terminal growth
- **Lease Operating Expense**: `pct_revenue` (typically 25-35% for E&P)
- **Capex**: `pct_revenue` (typically 35-50% for growth-focused E&P)
- **Receivables**: `days_outstanding` (~30-45 days)

### Stage 5: Valuation
- **WACC**:
  - Industry: Oil & Gas E&P (SIC 1311)
  - Size: Mid or Large (market cap $2B-$10B+ range)
  - Expected WACC: 8-12% (commodity risk premium)
  - Beta (Mkt): 1.15-1.35 (cyclical industry)
- **DCF**:
  - Free cash flow: Should show volatility (commodity exposure)
  - Terminal value: Gordon Growth vs Exit Multiple (6.5x EV/EBITDA typical)
  - Equity value: Cross-check against current market cap

### Stage 6: Report
- PDF should render successfully (~18-22 pages typical)
- All charts should display correctly
- Sensitivity heatmap should show material value range
- Tornado: Revenue and capex should be top sensitivity drivers

## Validation Criteria

### Regression Test Tolerances

| Metric | Tolerance |
|--------|-----------|
| Financial statement line items | 0.1% or $1M, whichever larger |
| Ratios (margins, DSO, etc.) | 0.5 percentage points |
| WACC | 0.1 percentage points |
| Equity value per share | 1% or $0.50, whichever larger |
| Integrity check residuals | Match exactly (deterministic) |
| SHA-256 manifests | Not compared (includes timestamps) |

### Acceptance Criteria

Test passes if:
1. All stages complete without errors
2. All integrity checks pass (HALT failures = test failure)
3. Output CSVs match expected within tolerance
4. PDF renders successfully (>0 bytes, valid PDF structure)
5. Valuation results reasonable (WACC 5-20%, equity value positive)

Test warnings (not failures):
- Minor differences in projected periods (model refinements)
- Chart styling differences (ggplot2 version changes)
- PDF page count ±1 page (content reflow)

## Known Characteristics

### Historical Data (2019-2024)
- **2020 Anomaly**: COVID-19 oil price crash
  - Expect impairment charges
  - Negative FCF likely
  - Capex cuts
- **2021-2022 Recovery**: Commodity price rebound
  - Strong cash flow
  - Debt paydown
- **2023-2024**: Stabilization

### Projection Challenges
- **Commodity Price Assumption**: Model assumes stable prices (no explicit forecast)
- **Depletion Rate**: High D&A relative to capex (declining production base)
- **Hedging**: Not explicitly modeled (affects FCF volatility)

### Valuation Considerations
- **Cyclicality**: Current trading multiple varies with oil price
- **Reserves**: Not explicitly valued (proved reserves NPV)
- **ESG Factors**: Transition risk not quantified

## Updating Expected Outputs

When intentionally changing model logic:

```bash
# Generate new expected outputs
./examples/sm_energy/run_test.sh full

# Review changes
python tests/compare_outputs.py \
  --expected examples/sm_energy/expected_outputs \
  --actual /tmp/sm_test_YYYYMMDD_HHMMSS \
  --verbose

# If changes are correct, update expected outputs
cp -r /tmp/sm_test_YYYYMMDD_HHMMSS/* examples/sm_energy/expected_outputs/

# Document changes
git add examples/sm_energy/expected_outputs/
git commit -m "test: Update SM Energy expected outputs for [reason]"
```

## Troubleshooting

### Test Fails at Stage 1 (WRDS)
- Check WRDS credentials: `echo $WRDS_USERNAME`
- Verify SM Energy gvkey hasn't changed
- Use cached data test instead

### Integrity Checks Fail
- Review `integrity_log.csv` for specific failures
- Check if Compustat data was restated
- May need to adjust tolerance in `config/integrity_tolerances.yaml`

### Valuation Differs Significantly
- Compare WACC components (beta lookup may have changed)
- Check terminal growth assumption
- Verify shares outstanding and debt balance

### PDF Rendering Fails
- Ensure Quarto and LaTeX installed: `quarto check`
- Check for R package errors in console output
- Try HTML render first to isolate LaTeX issues

## Related Test Cases

- **PAAS** (`examples/paas/`): Validation case for metals & mining sector
- See `examples/paas/README.md` for comparison

## Continuous Integration

This test case is run automatically on:
- Every commit to `main` branch
- Pull requests targeting `main`
- Weekly cron schedule (Monday 9am UTC)

CI configuration: `.github/workflows/test.yml`

---

*Last Updated: 2026-05-16*
