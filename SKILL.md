# Three-Statement Financial Model Skill

## Overview

A comprehensive financial modeling system that builds three-statement models (Income Statement, Balance Sheet, Cash Flow Statement) from company financial data, projects future periods, performs DCF valuation, and generates publication-quality PDF reports.

**Version**: 1.0.0
**Status**: Production Ready
**License**: Educational Use

---

## Features

### Data Extraction
- **Primary Source**: Compustat Fundamentals via WRDS
- **Fallback**: SEC EDGAR (text filings + XBRL)
- **LLM Enhancement**: Claude-based MD&A analysis for one-time items
- **Data Quality**: Standardized chart of accounts with synonym matching
- **Reproducibility**: SHA-256 hashing of all inputs

### Financial Statement Analysis
- **6 Supporting Schedules**: Working Capital, Debt, PP&E, Intangibles, Tax, Equity
- **8 Integrity Checks**: Balance sheet balance, cash flow reconciliation, NI→RE flow, etc.
- **Configurable Tolerances**: Absolute and relative thresholds with HALT/WARN severity

### Projection Engine
- **13 Projection Methods**: Growth rate, % of revenue, days outstanding, regression, ARIMA, mean reversion, and more
- **Auto-Parameter Calculation**: Historical analysis with flag generation
- **Continuous Validation**: Integrity checks after each projected period
- **Flexible Configuration**: Method overrides and custom parameters

### Valuation
- **WACC Calculation**: Fama-French four-factor model with industry/size-based beta lookup
- **DCF Analysis**: Free cash flow projection with mid-year discounting
- **Terminal Value**: Dual methods (Gordon Growth + Exit Multiple) with cross-check
- **EV → Equity Bridge**: Complete adjustments (net debt, NCI, preferred, associates)
- **Reality Checks**: Implied multiples vs. current trading

### Sensitivity & Scenarios
- **2D Heatmap**: WACC × terminal growth sensitivity grid
- **Tornado Diagram**: Ranked driver sensitivity (±10% shocks)
- **Scenario Analysis**: Bull/Base/Bear with configurable assumptions

### Reporting
- **PDF Output**: 15-25 page LaTeX-formatted professional report
- **HTML Option**: Self-contained web version
- **Comprehensive Content**: Executive summary, historical analysis, projections, valuation, sensitivity, appendices
- **Visualizations**: ggplot2 charts (line, bar, heatmap, tornado)

---

## Prerequisites

### Required Software

**Python 3.9+**
```bash
python3 --version  # Should be 3.9 or higher
```

**R 4.0+**
```bash
R --version  # Should be 4.0 or higher
```

**Quarto 1.4+** (for PDF reports)
```bash
quarto --version  # Install from https://quarto.org
```

**LaTeX Distribution** (for PDF rendering)
```bash
# Option A: TinyTeX (recommended, lightweight)
quarto install tinytex

# Option B: Full TeX Live
# macOS: brew install --cask mactex
# Linux: sudo apt-get install texlive-full
```

### Required Data Access

**WRDS/Compustat** (primary data source)
- Institutional subscription required
- Credentials: username + password
- Set via environment variables or config file

**Claude API** (for MD&A extraction)
- Anthropic API key
- Set via `ANTHROPIC_API_KEY` environment variable

### Python Packages

```bash
pip install pandas pyarrow pyyaml anthropic python-dotenv wrds
```

### R Packages

```r
install.packages(c(
  "data.table",
  "yaml",
  "arrow",
  "jsonlite",
  "ggplot2",
  "knitr",
  "scales",
  "gridExtra",
  "kableExtra"
))

# Optional for ARIMA projection
install.packages("forecast")
```

---

## Quick Start

### 1. Setup Credentials

**WRDS (required)**:
```bash
export WRDS_USERNAME="your_username"
export WRDS_PASSWORD="your_password"
```

Or create `~/.wrds_credentials`:
```
username=your_username
password=your_password
```

**Claude API (required)**:
```bash
export ANTHROPIC_API_KEY="sk-ant-..."
```

### 2. Run Complete Pipeline

```bash
# Run all stages for ticker SM
python orchestrator.py \
  --ticker SM \
  --output-dir ./outputs/SM_$(date +%Y%m%d) \
  --stage all

# This will:
# 1. Extract data from WRDS/Compustat
# 2. Build supporting schedules
# 3. Run integrity checks
# 4. Pause at CP1 for mapping confirmation
# 5. Generate projection assumptions
# 6. Pause at CP4 for assumption review
# 7. Project financials (5 years)
# 8. Calculate WACC and perform DCF valuation
# 9. Generate sensitivity analysis
# 10. Render PDF report
```

### 3. Review Outputs

```bash
# Main deliverables
./outputs/SM_20240516/
├── SM_financial_model.pdf          # Final report
├── statements_historical.csv       # Historical financials
├── projected_statements.csv        # Projected financials
├── valuation.json                  # DCF results
├── wacc_calculation.md            # WACC breakdown
└── sensitivity_analysis.json      # Sensitivity results
```

---

## Usage Guide

### Command-Line Interface

**Basic Syntax**:
```bash
python orchestrator.py --ticker TICKER [options]
```

**Required Arguments**:
- `--ticker TICKER`: Stock ticker symbol (e.g., SM, AAPL, XOM)

**Common Options**:
- `--output-dir DIR`: Output directory (default: `./outputs/TICKER_TIMESTAMP`)
- `--stage STAGE`: Run specific stage or 'all' (default: all)
  - Stages: `extract`, `schedules`, `integrity`, `assumptions`, `project`, `report`, `all`
- `--config FILE`: Path to configuration YAML (optional overrides)
- `--checkpoint-approve CP`: Auto-approve checkpoint (e.g., `cp1`, `cp4`)
- `--verbose`: Enable verbose logging

**Examples**:

```bash
# Extract data only
python orchestrator.py --ticker AAPL --stage extract

# Run with custom config
python orchestrator.py --ticker XOM --config my_config.yaml

# Auto-approve checkpoints (for CI)
python orchestrator.py \
  --ticker SM \
  --checkpoint-approve cp1 \
  --checkpoint-approve cp4

# Verbose output
python orchestrator.py --ticker MSFT --verbose
```

### Configuration File

Create a YAML file to override defaults:

```yaml
# my_config.yaml

company:
  name: "Custom Company Name"
  sic_code: 1311

projection:
  horizon_years: 7  # Override default 5 years
  terminal_growth_rate: 0.03  # 3% instead of 2.5%

  method_overrides:
    revenue:
      method: arima  # Use ARIMA instead of growth_rate
      params:
        seasonal: true

    capital_expenditures:
      method: pct_revenue
      params:
        target_ratio: 0.35  # Fixed at 35%

wacc:
  risk_free_rate: 0.05  # Override default 4.5%

valuation:
  current_price: 50.00  # For reality check
  shares_outstanding: 100_000_000
  exit_multiple: 8.0  # EV/EBITDA
```

**Use configuration**:
```bash
python orchestrator.py --ticker SM --config my_config.yaml
```

---

## Workflow & Checkpoints

The pipeline includes 4 checkpoints for quality control:

### Stage 1: Extraction → **CP1 (Hard-Stop)**

**What happens**:
- Query WRDS/Compustat for company data
- Map Compustat item codes to standardized names
- Fetch SEC 10-K for MD&A analysis
- LLM extraction of one-time items

**Checkpoint 1: Mapping Confirmation**
- **Location**: `checkpoints/cp1_mapping/mapping_review.md`
- **Purpose**: Review unmapped items and LLM-extracted flags
- **Action Required**: Verify mapping quality

**Approve**:
```bash
# Review the file, then re-run with:
python orchestrator.py --ticker SM --checkpoint-approve cp1
```

### Stage 2: Schedules → **CP2 (Soft-Pause)**

**What happens**:
- Build 6 supporting schedules (WC, debt, PP&E, etc.)
- Calculate derived metrics (DSO, DIO, DPO, implied rates)

**Checkpoint 2: Schedule Summary**
- **Location**: `checkpoints/cp2_schedules/schedules_diff.md`
- **Purpose**: Show schedules built and warnings
- **Auto-proceeds in 5 seconds** (or use `--checkpoint-review cp2`)

### Stage 3: Integrity → **CP3 (Soft-Pause)**

**What happens**:
- Run 8 integrity checks on historical periods
- Validate: BS balance, CFS reconcile, cash tie, NI→RE, depreciation, etc.

**Checkpoint 3: Integrity Summary**
- **Location**: `checkpoints/cp3_integrity/integrity_summary.md`
- **Purpose**: Report any warnings (HALT failures stop execution)
- **Auto-proceeds if no HALT failures**

### Stage 4: Assumptions → **CP4 (Hard-Stop)**

**What happens**:
- Auto-calculate projection parameters from historical data
- Generate flags for items requiring attention
- Build assumption sheet with methods and parameters

**Checkpoint 4: Assumption Sign-Off**
- **Location**: `checkpoints/cp4_assumptions/assumption_sheet.csv`
- **Purpose**: User reviews/edits projection methods
- **Action Required**: Approve or modify assumptions

**Modify assumptions** (optional):
```bash
# Edit the CSV file
nano checkpoints/cp4_assumptions/assumption_sheet.csv

# Change methods or parameters as needed
# Then approve:
python orchestrator.py --ticker SM --checkpoint-approve cp4
```

### Stages 5-6: Projection, Valuation, Report

**What happens**:
- Project financials period-by-period (5 years default)
- Continuous integrity checks after each period
- Calculate WACC using Fama-French four-factor model
- Perform DCF valuation with terminal value
- Generate sensitivity analysis
- Render PDF report with Quarto

**No checkpoints** - runs to completion

---

## Output Files

### Primary Deliverables

| File | Description |
|------|-------------|
| `{TICKER}_financial_model.pdf` | Publication-quality report (15-25 pages) |
| `statements_historical.parquet/.csv` | Historical financials (standardized) |
| `projected_statements.parquet/.csv` | Projected financials (5 years) |
| `valuation.json` | Complete DCF valuation results |
| `wacc_calculation.json/.md` | WACC breakdown and sensitivity |
| `sensitivity_analysis.json` | Heatmap, tornado, scenarios |

### Supporting Files

| File | Description |
|------|-------------|
| `schedule_*.csv` | 6 supporting schedules |
| `integrity_log.csv` | All integrity check results |
| `assumption_sheet.csv` | Projection assumptions with parameters |
| `run_manifest.json` | Reproducibility manifest with SHA-256 hashes |
| `metadata.json` | Company metadata (ticker, SIC, fiscal year end) |
| `notes.md` | Unmapped items, flags, restatements |

### Checkpoint Artifacts

| Directory | Contents |
|-----------|----------|
| `checkpoints/cp1_mapping/` | Mapping review markdown |
| `checkpoints/cp2_schedules/` | Schedule summary and diff |
| `checkpoints/cp3_integrity/` | Integrity check summary |
| `checkpoints/cp4_assumptions/` | Assumption sheet CSV + markdown |

---

## Projection Methods

The skill supports 13 projection methods. The orchestrator auto-selects methods based on line item type, but you can override via configuration.

### 1. **Percentage of Revenue** (`pct_revenue`)

Project as percentage of revenue using historical average.

**Best for**: Operating expenses, COGS, depreciation
**Parameters**:
- `lookback_periods`: Number of periods to average (default: 3)
- `target_ratio`: Optional fixed ratio override

**Example**:
```yaml
sg_and_a_expense:
  method: pct_revenue
  params:
    lookback_periods: 3
    target_ratio: 0.25  # Optional: fix at 25%
```

### 2. **Growth Rate** (`growth_rate`)

Apply growth rate to last historical value with optional tapering.

**Best for**: Revenue, operating income, equity
**Parameters**:
- `growth_rate`: Annual growth rate (if null, computed as CAGR)
- `calculation_method`: `cagr`, `average`, or `most_recent`
- `taper_to_terminal`: Taper to terminal growth (default: true)
- `taper_years`: Years over which to taper (default: 3)

**Example**:
```yaml
revenue:
  method: growth_rate
  params:
    calculation_method: cagr
    taper_to_terminal: true
    taper_years: 3
```

### 3. **Days Outstanding** (`days_outstanding`)

Project using days outstanding metric (DSO, DIO, DPO).

**Best for**: Accounts receivable, inventory, accounts payable
**Parameters**:
- `days`: Target days outstanding (if null, computed from history)
- `driver`: Revenue or COGS driver
- `lookback_periods`: Periods to average (default: 3)

**Example**:
```yaml
accounts_receivable:
  method: days_outstanding
  params:
    driver: revenue
    days: 45  # Optional: fix at 45 days
```

### 4. **Held Flat** (`held_flat`)

Hold at last historical value.

**Best for**: Other assets, goodwill, preferred stock
**Parameters**:
- `base_period`: `last` or `average`

**Example**:
```yaml
goodwill:
  method: held_flat
  params:
    base_period: last
```

### 5. **Linear Regression** (`regression`)

Project using linear regression on historical data.

**Best for**: Any item with clear trend
**Parameters**:
- `min_observations`: Minimum periods required (default: 4)
- `confidence_level`: Confidence level (default: 0.95)

**Example**:
```yaml
other_assets:
  method: regression
  params:
    min_observations: 4
```

### 6. **Schedule-Driven** (`schedule`)

Calculated from supporting schedule.

**Best for**: Depreciation, interest expense, tax expense
**Parameters**:
- `schedule_name`: Name of driving schedule
- `calculation`: Formula

**Example**:
```yaml
depreciation_and_amortization:
  method: schedule
  params:
    schedule_name: ppe
    calculation: depreciation_expense
```

### 7. **Manual Override** (`manual`)

User-provided values for each period.

**Best for**: Special situations, one-time items
**Parameters**:
- `values`: Array of values for each projection period

**Example**:
```yaml
restructuring_charge:
  method: manual
  params:
    values: [50000000, 0, 0, 0, 0]  # $50M in year 1 only
```

### 8. **Mean Reversion** (`mean_reversion`)

Converge to target ratio over time.

**Best for**: Margins trending away from sustainable level
**Parameters**:
- `target_ratio`: Target ratio to converge to
- `reversion_years`: Years to reach target (default: 3)
- `base_ratio`: Starting ratio (defaults to last historical)

**Example**:
```yaml
operating_expenses:
  method: mean_reversion
  params:
    target_ratio: 0.30  # Revert to 30% of revenue
    reversion_years: 3
```

### 9. **Cyclical Average** (`cyclical_average`)

Project at business cycle average.

**Best for**: Cyclical industries (O&G, mining, autos)
**Parameters**:
- `cycle_length`: Length of business cycle in years
- `metric`: `ratio`, `absolute`, or `growth`

**Example**:
```yaml
revenue:
  method: cyclical_average
  params:
    cycle_length: 5
    metric: growth
```

### 10. **ARIMA Time Series** (`arima`)

Auto-ARIMA time series forecast.

**Best for**: Items with seasonal patterns
**Parameters**:
- `seasonal`: Include seasonal component (default: false)
- `confidence_interval`: Confidence interval (default: 0.80)
- `min_observations`: Minimum data points (default: 8)

**Requires**: R package `forecast`

**Example**:
```yaml
revenue:
  method: arima
  params:
    seasonal: true
    min_observations: 8
```

### 11-13. **Advanced Methods**

- **ETS** (`ets`): Exponential smoothing
- **Paired** (`paired`): Joint projection with constraint
- **Segment Buildup** (`segment_buildup`): Project by segment and aggregate

*See `config/projection_methods.yaml` for full specifications*

---

## WACC Calculation

### Fama-French Four-Factor Model

The skill calculates cost of equity using the Fama-French four-factor model:

**r_e = r_f + β_mkt × (Mkt-RF) + β_smb × SMB + β_hml × HML + β_wml × WML**

Where:
- **r_f**: Risk-free rate (10-year Treasury, default 4.5%)
- **β_mkt**: Market beta (from industry/size lookup)
- **β_smb**: Size beta (Small Minus Big)
- **β_hml**: Value beta (High Minus Low book-to-market)
- **β_wml**: Momentum beta (Winners Minus Losers)

### Industry/Size-Based Beta Lookup

Beta loadings are determined by:
1. **SIC Code** → Industry classification (11 sectors)
2. **Market Cap** → Size category (micro/small/mid/large)

**Example**: SM Energy (SIC 1311, $5B market cap)
- Industry: Oil & Gas E&P
- Size: Mid ($2B-$10B)
- Loadings: β_mkt=1.25, β_smb=0.35, β_hml=0.50, β_wml=0.10

**Factor Premiums** (historical averages, configurable):
- Market: 6.0%
- SMB: 2.0%
- HML: 3.0%
- WML: 4.0%

### Cost of Debt

Implied from debt schedule:
- **r_d = Interest Expense / Average Debt Balance**
- **After-tax**: r_d × (1 − Effective Tax Rate)

### WACC Formula

**WACC = w_e × r_e + w_d × r_d × (1 − tax)**

Where:
- **w_e**: Market value weight of equity
- **w_d**: Market value weight of debt

### Customization

Override defaults in configuration:

```yaml
wacc:
  risk_free_rate: 0.05  # 5% instead of 4.5%

  factor_premiums:
    market: 0.065  # 6.5% instead of 6.0%
    smb: 0.025
    hml: 0.035
    wml: 0.045

  # Or override beta directly
  beta_override:
    beta_mkt: 1.30
    beta_smb: 0.40
    beta_hml: 0.55
    beta_wml: 0.12
```

---

## DCF Valuation

### Free Cash Flow

**FCF = NOPAT + D&A − ΔNWC − Capex**

Where:
- **NOPAT**: Net Operating Profit After Tax = EBIT × (1 − tax rate)
- **D&A**: Depreciation & Amortization (non-cash add-back)
- **ΔNWC**: Change in Net Working Capital (cash trap if increasing)
- **Capex**: Capital Expenditures (cash outflow)

### Terminal Value

**Two methods with cross-check:**

1. **Gordon Growth Model**:
   - TV = FCF_{n+1} / (WACC − g)
   - Where FCF_{n+1} = FCF_n × (1 + g)

2. **Exit Multiple Method**:
   - TV = EBITDA_n × Exit_EV/EBITDA
   - Industry-specific multiples from `schemas/industry_factors.yaml`

**Cross-check**: Flag if methods differ by >20%

**Method used**: Midpoint if within 20%, else Gordon Growth

### Discounting

**Mid-year convention**:
- PV_t = FCF_t / (1 + WACC)^(t − 0.5)
- Assumes cash flows occur mid-year

**Enterprise Value**:
- EV = Σ PV(FCF) + PV(Terminal Value)

### EV → Equity Bridge

**Equity Value = EV − Net Debt − NCI − Preferred + Associates**

Where:
- **Net Debt**: Total Debt − Cash
- **NCI**: Non-Controlling Interest
- **Preferred**: Preferred Stock
- **Associates**: Equity Method Investments

**Equity Value per Share = Equity Value / Diluted Shares Outstanding**

---

## Report Structure

The generated PDF report includes:

### 1. Executive Summary (1 page)
- Company overview (ticker, SIC, industry)
- Historical performance (revenue CAGR, EBITDA margin)
- Valuation summary (equity value, upside/downside)
- Material flags from MD&A

### 2. Data Sources & Methodology (1 page)
- Compustat query details
- SEC filings referenced
- Standardization approach
- Projection methodology
- Reproducibility (run manifest hash)

### 3. Historical Analysis (3-4 pages)
- Income Statement table (5 years)
- Balance Sheet tables (assets, liabilities & equity)
- Cash Flow Statement table
- Revenue and margin trend charts
- Working capital analysis (DSO/DIO/DPO)
- Integrity check summary

### 4. Projection Assumptions (2-3 pages)
- Assumption summary by method
- Key assumptions table with flags
- Parameter details

### 5. Projected Financials (3-4 pages)
- Projected statements (last 3 historical + all projected)
- Revenue and margin projection charts
- Visual separation of historical vs. projected

### 6. Valuation (3-4 pages)
- WACC calculation with component breakdown
- Fama-French four-factor table
- DCF: FCF table, terminal value, PV calculations
- EV → Equity bridge
- Implied multiples reality check
- WACC × growth sensitivity heatmap
- Tornado diagram (ranked driver sensitivity)

### 7. Scenario Analysis (1-2 pages)
- Bull/Base/Bear comparison table
- Scenario assumptions
- Bar chart visualization

### 8. Appendices
- Run manifest (full JSON)
- Complete integrity check log
- Software versions

**Render report**:
```bash
./render_report.sh OUTPUT_DIR TICKER "Company Name"
```

---

## Testing

### Unit Tests

Run Python unit tests:
```bash
python tests/test_projection_methods.py
```

**Coverage**:
- Utils (CAGR, safe division, normalization)
- Projection methods (9 methods)
- WACC calculation (four-factor model)
- FCF calculation (formula validation)

### Reference Cases

**SM Energy** (primary reference case):
```bash
cd examples/sm_energy

# Full pipeline with WRDS
./run_test.sh full

# Cached data (no WRDS API calls)
./run_test.sh cached

# Comparison only
./run_test.sh compare
```

**PAAS** (validation case):
```bash
cd examples/paas
./run_test.sh cached
```

### Regression Testing

Compare outputs to expected results:
```bash
python tests/compare_outputs.py \
  --expected examples/sm_energy/expected_outputs \
  --actual /tmp/sm_energy_20240516_143000 \
  --tolerance-pct 0.001 \
  --tolerance-abs 1000000 \
  --verbose
```

### Run All Tests

```bash
# Unit tests only
./run_all_tests.sh unit

# Integration tests
./run_all_tests.sh integration

# All tests
./run_all_tests.sh all
```

---

## Troubleshooting

### WRDS Connection Issues

**Error**: `EOF when reading a line`

**Cause**: WRDS library requires interactive terminal

**Solution**:
```bash
# Ensure credentials are set
echo $WRDS_USERNAME  # Should not be empty

# Run interactively (not as background job)
python orchestrator.py --ticker SM

# For CI, use cached data:
cd examples/sm_energy
./run_test.sh cached
```

### Integrity Check Failures

**Error**: `Integrity check HALT: bs_balance failed`

**Cause**: Balance sheet doesn't balance (Assets ≠ Liab + Equity)

**Solutions**:
1. Review `integrity_log.csv` for residual amount
2. Check `likely_source` field in error message
3. Adjust tolerance in `config/integrity_tolerances.yaml` (if justified)
4. Re-run Stage 1 to refresh data (may be restatement)

### Projection Errors

**Error**: `Failed to project line_item: revenue`

**Cause**: Method-specific issue (insufficient data, invalid parameters)

**Solutions**:
1. Check assumption sheet: `checkpoints/cp4_assumptions/assumption_sheet.csv`
2. Review flags column for warnings
3. Override method in configuration:
   ```yaml
   revenue:
     method: growth_rate  # Switch to simpler method
     params:
       calculation_method: average
   ```

### PDF Rendering Issues

**Error**: `! pdflatex not found`

**Solution**:
```bash
# Install TinyTeX
quarto install tinytex

# Or verify existing installation
which pdflatex
```

**Error**: `Package 'X' not found`

**Solution**:
```bash
# Update LaTeX packages
tlmgr update --all

# Or install specific package
tlmgr install <package_name>
```

### Missing R Packages

**Error**: `there is no package called 'X'`

**Solution**:
```r
# Install missing package
install.packages("X")

# For forecast (ARIMA)
install.packages("forecast")
```

---

## Advanced Usage

### Custom Projection Methods

Add new methods by extending `src/r/projection_methods.R`:

```r
# Add new method
project_my_method <- function(historical_values, ...) {
  # Your logic here

  list(
    projected = projected_values,
    method = "my_method",
    warnings = warnings
  )
}

# Register in dispatch
dispatch_projection <- function(method, params) {
  result <- switch(
    method,
    # ... existing methods ...
    "my_method" = do.call(project_my_method, params),
    stop(sprintf("Unknown method: %s", method))
  )
  result
}
```

### Batch Processing

Process multiple companies:

```bash
#!/bin/bash
TICKERS=("SM" "XOM" "CVX" "MRO" "OXY")

for ticker in "${TICKERS[@]}"; do
  echo "Processing $ticker..."

  python orchestrator.py \
    --ticker "$ticker" \
    --output-dir "./outputs/${ticker}_$(date +%Y%m%d)" \
    --checkpoint-approve cp1 \
    --checkpoint-approve cp4

  if [ $? -eq 0 ]; then
    echo "✓ $ticker completed"
  else
    echo "✗ $ticker failed"
  fi
done
```

### CI/CD Integration

**GitHub Actions example** (`.github/workflows/test.yml`):

```yaml
name: Financial Model Tests

on:
  push:
    branches: [ main ]
  pull_request:
    branches: [ main ]

jobs:
  test:
    runs-on: ubuntu-latest

    steps:
    - uses: actions/checkout@v2

    - name: Set up Python
      uses: actions/setup-python@v2
      with:
        python-version: '3.11'

    - name: Set up R
      uses: r-lib/actions/setup-r@v2

    - name: Install dependencies
      run: |
        pip install -r requirements.txt
        Rscript -e 'install.packages(c("data.table", "yaml", "arrow", "jsonlite"))'

    - name: Run unit tests
      run: ./run_all_tests.sh unit

    - name: Run integration tests
      run: ./run_all_tests.sh integration
```

### Docker Container

**Dockerfile**:

```dockerfile
FROM rocker/verse:4.3.1

# Install Python
RUN apt-get update && apt-get install -y \
    python3-pip \
    python3-dev

# Install Python packages
COPY requirements.txt /tmp/
RUN pip3 install -r /tmp/requirements.txt

# Install R packages
RUN R -e 'install.packages(c("data.table", "yaml", "arrow", "jsonlite", "ggplot2", "knitr", "kableExtra"))'

# Install Quarto
RUN wget https://github.com/quarto-dev/quarto-cli/releases/download/v1.4.549/quarto-1.4.549-linux-amd64.deb && \
    dpkg -i quarto-1.4.549-linux-amd64.deb

# Copy application
COPY . /app
WORKDIR /app

CMD ["/bin/bash"]
```

**Build and run**:
```bash
docker build -t financial-model .
docker run -it -v $(pwd)/outputs:/app/outputs financial-model
```

---

## Performance Considerations

### Execution Time

Typical execution times (MacBook Pro M1, 16GB RAM):

| Stage | Time | Notes |
|-------|------|-------|
| 1. Extraction | 30-60s | WRDS query + SEC API |
| 2. Schedules | 5-10s | Python processing |
| 3. Integrity | 5-10s | R validation |
| 4. Assumptions | 10-20s | R analysis |
| 5. Project & Value | 30-60s | R projection + WACC + DCF |
| 6. Report | 20-40s | Quarto rendering |
| **Total** | **2-4 min** | Full pipeline |

### Optimization Tips

1. **Use cached data** for testing:
   ```bash
   # First run: extract and save
   python orchestrator.py --ticker SM --stage extract

   # Subsequent runs: skip extraction
   python orchestrator.py --ticker SM --stage schedules
   ```

2. **Disable HTML reports** (PDF only faster):
   ```yaml
   output:
     generate_html: false
   ```

3. **Reduce projection horizon**:
   ```yaml
   projection:
     horizon_years: 3  # Instead of 5
   ```

4. **Skip sensitivity analysis** (for quick runs):
   ```yaml
   sensitivity:
     enabled: false
   ```

---

## Data Privacy & Security

### Sensitive Data Handling

**WRDS Credentials**:
- Never commit credentials to git
- Use environment variables or `~/.wrds_credentials` (chmod 600)
- Add to `.gitignore`: `config/wrds_credentials.yaml`

**Company Data**:
- All outputs contain proprietary financial data
- Do not commit to public repositories
- Add to `.gitignore`: `outputs/`, `checkpoints/`, `*.csv`, `*.parquet`

**Best Practices**:
```bash
# Secure credential file
chmod 600 ~/.wrds_credentials

# Verify gitignore
git status  # Should not show outputs/ or checkpoints/

# Clean up old runs
rm -rf /tmp/*_financial_model_*
```

---

## Support & Resources

### Documentation

- **This File**: Complete user guide
- **REPORTING_GUIDE.md**: PDF generation details
- **TESTING_GUIDE.md**: Testing procedures
- **GIT_WORKFLOW.md**: Version control guide
- **CREDENTIALS_SETUP.md**: Authentication setup
- **STATUS.md**: Implementation status and progress

### Examples

- **examples/sm_energy/**: Primary reference case (O&G E&P)
- **examples/paas/**: Validation case (metals & mining)

### Code Reference

- **src/python/**: Python modules (extraction, schedules)
- **src/r/**: R modules (projection, valuation)
- **config/**: Configuration files and schemas
- **tests/**: Unit and integration tests

### Issue Reporting

For bugs or feature requests:
1. Check existing issues in project repository
2. Provide minimal reproducible example
3. Include error messages and logs
4. Specify software versions (Python, R, Quarto)

---

## License & Citation

**License**: Educational Use Only

**Citation**:
```
Three-Statement Financial Model Skill
Version 1.0.0 (2026)
Financial Modeling Fall 2026, Yeshiva University
```

**Academic Integrity**:
- This tool is for educational purposes
- Students must understand and explain results
- Model assumptions must be justified
- Outputs should be validated against other sources

---

## Version History

**v1.0.0** (2026-05-16)
- Initial production release
- All 6 phases implemented
- 12,630 lines of code
- Complete documentation
- Reference test cases
- Regression testing suite

---

*For questions or support, refer to the documentation files or contact the course instructor.*
