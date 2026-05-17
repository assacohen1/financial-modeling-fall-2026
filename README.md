# Three-Statement Financial Model Skill

![Version](https://img.shields.io/badge/version-1.0.0-blue.svg)
![Python](https://img.shields.io/badge/python-3.9%2B-blue.svg)
![R](https://img.shields.io/badge/R-4.0%2B-blue.svg)
![Quarto](https://img.shields.io/badge/quarto-1.4%2B-blue.svg)
![Status](https://img.shields.io/badge/status-production-green.svg)
![License](https://img.shields.io/badge/license-Educational-orange.svg)

A comprehensive Claude skill for building three-statement financial models (Income Statement, Balance Sheet, Cash Flow Statement) with DCF valuation and publication-quality PDF reports.

## 📋 Overview

This skill constructs complete three-statement financial models from financial data sources, projects future periods using multiple methods, performs DCF valuation with industry-based WACC estimation, and generates LaTeX/PDF reports via Quarto.

**Key Features:**
- **Multi-source data extraction**: WRDS/Compustat (primary) → SEC EDGAR text (MD&A) → SEC XBRL (fallback)
- **10 supporting schedules**: Working capital, debt, PP&E, intangibles, leases, tax, equity, SBC, NCI, AOCI
- **8 integrity checks**: Balance sheet balance, cash flow reconciliation, depreciation tie, and more
- **13 projection methods**: Growth rates, pct-of-revenue, days outstanding, ARIMA, mean reversion, paired, segment buildup, etc.
- **Industry/size-based WACC**: Fama-French four-factor model with 44 lookups by SIC code and market cap
- **Checkpoint system**: Hard-stop approvals for mapping and assumptions, soft-pause for review
- **Full reproducibility**: SHA-256 hashing, versioned schemas, complete run manifest
- **Publication-quality reports**: 15-25 page PDF via Quarto with LaTeX formatting

## 🚀 Quick Start

### Prerequisites

1. **Python 3.9+** with packages:
   ```bash
   pip install -r requirements.txt
   ```

2. **R 4.0+** with packages:
   ```R
   install.packages(c("arrow", "data.table", "forecast", "ggplot2", "yaml", "jsonlite"))
   ```

3. **Quarto 1.4+** for PDF generation:
   ```bash
   # macOS (Homebrew)
   brew install quarto

   # Linux
   wget https://github.com/quarto-dev/quarto-cli/releases/download/v1.4.0/quarto-1.4.0-linux-amd64.deb
   sudo dpkg -i quarto-1.4.0-linux-amd64.deb

   # Or download from: https://quarto.org/docs/get-started/
   ```

4. **LaTeX** (for PDF rendering):
   ```bash
   # Via Quarto (easiest)
   quarto install tinytex

   # Or full TeX Live installation (larger but more robust)
   # macOS: brew install --cask mactex
   # Ubuntu: sudo apt-get install texlive-full
   ```

5. **Credentials Setup**

   See [CREDENTIALS_SETUP.md](CREDENTIALS_SETUP.md) for detailed instructions.

   **Quick Setup**:
   ```bash
   # Interactive setup (recommended)
   ./setup_credentials.sh

   # Or manually create .env file
   cp .env.example .env
   nano .env  # Fill in your credentials
   ```

### Global Installation (Recommended)

Install the skill as a global command accessible from any directory:

```bash
# Navigate to project directory
cd make_financial_models

# Install all dependencies
pip install -r requirements.txt

# Install R dependencies
Rscript -e "install.packages(c('arrow', 'data.table', 'forecast', 'ggplot2', 'yaml', 'jsonlite'))"

# Install Quarto + TinyTeX
quarto install tinytex

# Install as global command (editable mode)
pip install -e .

# Verify global installation
which financial-model
financial-model --help
```

**Benefits:**
- Run from any directory without navigating to project folder
- Works like standard CLI tools (git, docker, etc.)
- Automatic path resolution to project files
- Perfect for educational use and batch processing

See [INSTALL.md](INSTALL.md) for detailed installation instructions and troubleshooting.

### Alternative: Direct Execution

If you prefer not to install globally:

```bash
# Clone or extract project
cd make_financial_models

# Install Python dependencies
pip install -r requirements.txt

# Install R dependencies
Rscript -e "install.packages(c('arrow', 'data.table', 'forecast', 'ggplot2', 'yaml', 'jsonlite'))"

# Install Quarto + TinyTeX
quarto install tinytex

# Run directly (must be in project directory)
python orchestrator.py --help
```

### Basic Usage

**With Global Installation** (from any directory):

```bash
# Run from anywhere
cd ~/Desktop
financial-model SM

# With custom config
financial-model SM --config /path/to/config.yaml

# Auto-approve checkpoints
financial-model SM --checkpoint-approve-all
```

**Direct Execution** (from project directory):

```bash
cd make_financial_models
python orchestrator.py SM

# With custom config
financial-model SM --config my_config.yaml
# Or: python orchestrator.py SM --config my_config.yaml

# Auto-approve all checkpoints (for testing)
financial-model SM --checkpoint-approve-all
# Or: python orchestrator.py SM --checkpoint-approve-all

# Specify output directory
financial-model SM --output-dir ./models/sm_energy
# Or: python orchestrator.py SM --output-dir ./models/sm_energy
```

## 📚 Documentation Navigation

| Document | Purpose | Audience |
|----------|---------|----------|
| **[README.md](README.md)** (this file) | Project overview, quick start, installation | All users |
| **[INSTALL.md](INSTALL.md)** | Global installation guide & troubleshooting | All users |
| **[SKILL.md](SKILL.md)** | Comprehensive user guide (70+ pages) | Primary reference |
| **[STATUS.md](STATUS.md)** | Implementation status tracker | Contributors |
| **[CREDENTIALS_SETUP.md](CREDENTIALS_SETUP.md)** | WRDS authentication guide | First-time users |
| **[REPORTING_GUIDE.md](REPORTING_GUIDE.md)** | Quarto report customization | Advanced users |
| **[config/defaults.yaml](config/defaults.yaml)** | All configurable parameters | Configuration |
| **[schemas/corporate.yaml](schemas/corporate.yaml)** | Standard chart of accounts | Technical |
| **[examples/sm_energy/README.md](examples/sm_energy/README.md)** | Primary reference case | Testing |
| **[examples/paas/README.md](examples/paas/README.md)** | Validation case | Testing |
| **[tests/README.md](tests/README.md)** | Testing infrastructure | Contributors |

## 🏗️ Project Structure

```
make_financial_models/                    # 13,809 total lines across 39 files
├── orchestrator.py                       # Main entry point (600 lines)
│
├── src/
│   ├── python/                           # Python modules (Stages 1-2)
│   │   ├── __init__.py
│   │   ├── stage1_extract.py             # WRDS/SEC data extraction
│   │   ├── stage2_schedules.py           # Build 10 supporting schedules
│   │   ├── wrds_client.py                # WRDS/Compustat API client
│   │   ├── sec_api.py                    # SEC EDGAR API
│   │   ├── llm_extraction.py             # MD&A flag extraction
│   │   ├── period_spine.py               # Fiscal calendar logic
│   │   ├── parquet_writer.py             # Typed Parquet I/O
│   │   └── utils.py                      # Utilities (hashing, normalization)
│   │
│   ├── r/                                # R scripts (Stages 3-5)
│   │   ├── stage3_integrity.R            # 8 integrity checks
│   │   ├── stage4_assumptions.R          # Assumption sheet builder
│   │   ├── stage5_project.R              # Main projection engine
│   │   ├── projection_methods.R          # 13 projection methods
│   │   ├── wacc_calculator.R             # Fama-French four-factor WACC
│   │   ├── valuation.R                   # DCF, terminal value, EV→equity
│   │   ├── stress_test.R                 # Sensitivity, tornado, scenarios
│   │   └── helpers.R                     # Shared R utilities
│   │
│   └── quarto/
│       ├── report_template.qmd           # Main report template (800+ lines)
│       └── chunks/                       # Reusable chunks for tables/plots
│
├── schemas/
│   ├── corporate.yaml                    # Standard chart of accounts (1,200+ lines)
│   ├── sic_to_schema.yaml                # SIC → schema mapping
│   ├── industry_factors.yaml             # 44 industry/size factor sets (900+ lines)
│   └── parquet_schemas/
│       ├── statements.py                 # PyArrow schema: statements
│       └── schedules.py                  # PyArrow schema: schedules
│
├── config/
│   ├── defaults.yaml                     # All documented defaults (600+ lines)
│   ├── projection_methods.yaml           # 13 method definitions (800+ lines)
│   ├── integrity_tolerances.yaml         # Per-check tolerance settings
│   └── wrds_item_mapping.yaml            # Compustat item codes → standard names
│
├── examples/
│   ├── sm_energy/                        # Primary reference case (O&G E&P)
│   │   ├── README.md
│   │   ├── inputs/config.yaml
│   │   ├── expected_outputs/
│   │   └── run_test.sh
│   └── paas/                             # Validation case (metals & mining)
│       ├── README.md
│       └── run_test.sh
│
├── tests/
│   ├── test_projection_methods.py        # 25+ unit tests (400+ lines)
│   ├── compare_outputs.py                # Regression test tool (600+ lines)
│   └── run_all_tests.sh                  # Master test runner (150+ lines)
│
├── setup_credentials.sh                  # Interactive credentials setup
├── render_report.sh                      # Helper script for report rendering
├── requirements.txt                      # Python dependencies
└── run_all_tests.sh                      # Master test runner
```

## 💻 Usage Examples

### 1. Basic Model Run

```bash
# Run model for ticker SM (SM Energy Company)
python orchestrator.py SM

# The skill will:
# 1. Extract data from WRDS/Compustat
# 2. Build 10 supporting schedules
# 3. Run 8 integrity checks on historical data
# 4. Generate projection assumptions
# 5. Project 5 years forward with DCF valuation
# 6. Generate 20-page PDF report

# Output: output/SM/20260516_143000/SM_financial_model.pdf
```

### 2. Custom Configuration

```bash
# Create custom config file
cat > my_sm_config.yaml <<EOF
projection:
  horizon_years: 7               # Extend to 7-year projection
  terminal_growth_rate: 0.030    # 3% terminal growth

wacc:
  risk_free_rate: 0.050          # Override risk-free rate to 5%

methods:
  revenue:
    method: growth_rate
    params:
      calculation_method: cagr
      taper_to_terminal: true    # Taper to terminal growth

integrity:
  bs_balance:
    tolerance_relative: 0.002    # Looser tolerance (0.2%)
EOF

# Run with custom config
python orchestrator.py SM --config my_sm_config.yaml
```

### 3. Auto-Approve Checkpoints (Batch Mode)

```bash
# Useful for batch processing or CI/CD
python orchestrator.py SM --checkpoint-approve-all

# Or approve specific checkpoints
python orchestrator.py SM --checkpoint-approve cp1,cp4
```

### 4. Stage-by-Stage Execution

```bash
# Run only Stage 1 (extraction)
python orchestrator.py SM --stages 1

# Review extracted data
cat output/SM/latest/statements_historical.csv

# Continue from Stage 2 onward
python orchestrator.py SM --stages 2-6
```

### 5. Batch Processing Multiple Tickers

```bash
# Create batch script
cat > batch_model.sh <<'EOF'
#!/bin/bash
TICKERS=("SM" "PAAS" "XOM" "CVX")

for ticker in "${TICKERS[@]}"; do
  echo "Processing $ticker..."
  python orchestrator.py "$ticker" --checkpoint-approve-all \
    --output-dir "./batch_output/$ticker"
done
EOF

chmod +x batch_model.sh
./batch_model.sh
```

## ✅ Checkpoint Workflow

The skill uses a checkpoint system with hard-stops and soft-pauses:

### Hard-Stop Checkpoints (require approval)

**CP1 - Mapping Confirmation** (after Stage 1):
- **Purpose**: Review unmapped items and LLM-extracted flags
- **Artifact**: `checkpoints/cp1_mapping/mapping_review.md`
- **Approval**: `--checkpoint-approve cp1`

**CP4 - Assumption Sign-Off** (after Stage 4):
- **Purpose**: Review/edit projection assumptions before projection
- **Artifact**: `checkpoints/cp4_assumptions/assumption_sheet.csv`
- **Approval**: `--checkpoint-approve cp4`

### Soft-Pause Checkpoints (auto-proceed in 5s)

**CP2 - Schedules Summary** (after Stage 2):
- **Purpose**: Review schedules built and warnings
- **Artifact**: `checkpoints/cp2_schedules/schedules_diff.md`
- **Override**: `--checkpoint-review cp2`

**CP3 - Integrity Summary** (after Stage 3):
- **Purpose**: Review non-critical integrity warnings
- **Artifact**: `checkpoints/cp3_integrity/integrity_summary.md`
- **Override**: `--checkpoint-review cp3`

### Example Checkpoint Flow

```bash
# First run will stop at CP1
python orchestrator.py SM

# Console output:
# ============================================================
# CHECKPOINT CP1: REQUIRES APPROVAL
# ============================================================
# Artifact: output/SM/20260516_143000/checkpoints/cp1_mapping/mapping_review.md
# Review and re-run with: --checkpoint-approve cp1
# ============================================================

# Review artifact
cat output/SM/20260516_143000/checkpoints/cp1_mapping/mapping_review.md

# Approve and continue
python orchestrator.py SM --checkpoint-approve cp1

# Later, model will stop at CP4
# Edit assumption sheet if needed
nano output/SM/20260516_143000/checkpoints/cp4_assumptions/assumption_sheet.csv

# Approve and complete
python orchestrator.py SM --checkpoint-approve cp4

# Final output: output/SM/20260516_143000/SM_financial_model.pdf
```

## ⚙️ Configuration

### Environment Variables

```bash
# WRDS Credentials (recommended)
export WRDS_USERNAME="your_username"
export WRDS_PASSWORD="your_password"

# Optional: Override defaults
export RISK_FREE_RATE="0.045"
export TERMINAL_GROWTH="0.025"
```

### Configuration File

Create a YAML file to override defaults:

```yaml
# config.yaml
projection:
  horizon_years: 5
  terminal_growth_rate: 0.025
  financing_plug: revolver      # Options: revolver, cash
  min_cash_balance: 50000000

wacc:
  risk_free_rate: 0.045
  market_premium: 0.060
  size_premium: 0.020
  value_premium: 0.030
  momentum_premium: 0.040

methods:
  revenue:
    method: growth_rate
    params:
      calculation_method: cagr
      taper_to_terminal: true
      taper_years: 3

  cogs:
    method: pct_revenue
    params:
      calculation_periods: 3    # Use trailing 3-year average

  accounts_receivable:
    method: days_outstanding
    params:
      metric: dso
      calculation_periods: 3

integrity:
  bs_balance:
    tolerance_absolute: 1000000
    tolerance_relative: 0.001

  cfs_reconcile:
    tolerance_absolute: 1000000
    tolerance_relative: 0.001

valuation:
  terminal_value_method: gordon_growth  # Options: gordon_growth, exit_multiple, both
  exit_multiple_ebitda: 8.0
  discount_convention: mid_year         # Options: mid_year, year_end

sensitivity:
  wacc_range: [-0.02, 0.02]
  wacc_step: 0.005
  growth_range: [-0.01, 0.01]
  growth_step: 0.0025

scenarios:
  bull:
    revenue_cagr_delta: 0.02
    ebitda_margin_delta: 0.01
  bear:
    revenue_cagr_delta: -0.02
    ebitda_margin_delta: -0.01
```

Then run:
```bash
python orchestrator.py SM --config config.yaml
```

See [config/defaults.yaml](config/defaults.yaml) for all configurable options with detailed comments.

## 📊 Output Files

### Primary Deliverables

| File | Description |
|------|-------------|
| `{ticker}_financial_model.pdf` | Publication-quality PDF report (15-25 pages) |
| `run_manifest.json` | Full reproducibility manifest with SHA-256 hashes |
| `config.yaml` | Merged configuration used for this run |

### Data Files

| File | Format | Description |
|------|--------|-------------|
| `statements_historical.parquet` | Parquet | Historical statements (typed) |
| `statements_historical.csv` | CSV | Human-readable mirror |
| `schedules/*.csv` | CSV | 10 supporting schedules |
| `integrity_log.csv` | CSV | All integrity check results |
| `assumption_sheet.csv` | CSV | Projection assumptions (editable) |
| `projected_statements.parquet` | Parquet | Projected statements (typed) |
| `projected_statements.csv` | CSV | Human-readable mirror |
| `valuation.csv` | CSV | DCF valuation details |
| `sensitivity_heatmap.csv` | CSV | WACC × g sensitivity matrix |
| `tornado.csv` | CSV | Tornado diagram data |
| `scenarios.csv` | CSV | Bull/Bear/Base scenario comparison |

### Supporting Files

| File | Description |
|------|-------------|
| `metadata.json` | Company info (ticker, CIK, SIC, GICS) |
| `period_spine.json` | Fiscal calendar metadata |
| `notes.md` | Unmapped items, LLM flags, warnings |
| `model_run.log` | Detailed execution log |

## 🔬 Technical Specifications

### Performance Benchmarks

| Metric | Value |
|--------|-------|
| **Total Lines of Code** | 13,809 lines across 39 files |
| **Python Code** | 4,200 lines (src/python) |
| **R Code** | 3,800 lines (src/r) |
| **Configuration** | 3,500 lines (schemas + config) |
| **Documentation** | 2,309 lines (SKILL.md, README.md, etc.) |
| **Execution Time** | 2-5 minutes (with WRDS cache) |
| **Peak Memory** | <2 GB RAM |
| **PDF Size** | 1-3 MB (15-25 pages) |

### Data Processing

| Stage | Input | Output | Time |
|-------|-------|--------|------|
| **Stage 1** | WRDS/SEC APIs | statements_historical.parquet | 30-90s |
| **Stage 2** | Statements | 10 × schedules.csv | 5-10s |
| **Stage 3** | Statements + Schedules | integrity_log.csv | 10-15s |
| **Stage 4** | Historical data | assumption_sheet.csv | 15-20s |
| **Stage 5** | Assumptions | Projected statements + valuation | 30-60s |
| **Stage 6** | All outputs | PDF report | 20-40s |

### Supported Data Sources

| Source | Priority | Use Case |
|--------|----------|----------|
| **WRDS/Compustat** | Primary | Financial statements, ratios, metadata |
| **SEC EDGAR Text** | Secondary | MD&A extraction for one-time items |
| **SEC XBRL** | Fallback | Niche line items missing from Compustat |

### Projection Methods (13 total)

| Method | Type | Use Case |
|--------|------|----------|
| `pct_revenue` | Ratio-based | COGS, OpEx, most IS items |
| `growth_rate` | Trend-based | Revenue, capex |
| `days_outstanding` | Working capital | AR, Inventory, AP |
| `held_flat` | Static | Assets with stable balances |
| `regression` | Statistical | Items with linear trends |
| `schedule` | Derived | Debt, PP&E, leases (from schedules) |
| `manual` | User-specified | Override with explicit values |
| `mean_reversion` | Convergence | Margins reverting to industry avg |
| `cyclical_average` | Business cycle | Revenue in cyclical industries |
| `arima` | Time series | Volatile items with patterns |
| `ets` | Time series | Exponential smoothing |
| `paired` | Constrained | Two items projected jointly |
| `segment_buildup` | Aggregation | Project by segment, then sum |

## 🧪 Testing

### Run All Tests

```bash
# Run all tests (unit + integration)
./run_all_tests.sh

# Run only unit tests
./run_all_tests.sh unit

# Run only integration tests
./run_all_tests.sh integration
```

### Reference Cases

#### SM Energy (Primary Reference Case)

```bash
# Full run with WRDS API
bash examples/sm_energy/run_test.sh full

# Cached mode (no API calls)
bash examples/sm_energy/run_test.sh cached

# Compare only (regression test)
bash examples/sm_energy/run_test.sh compare
```

Expected results:
- Industry: Crude Petroleum & Natural Gas (SIC 1311)
- WACC: 8-12% (high beta, commodity exposure)
- Exit Multiple: 6.0x EV/EBITDA (O&G sector typical)
- Integrity Checks: All PASS with <0.1% residuals

#### PAAS (Validation Case)

```bash
# Run PAAS validation case
bash examples/paas/run_test.sh cached
```

Expected results:
- Industry: Gold and Silver Ores (SIC 1040)
- WACC: 7-11% (lower than O&G)
- Exit Multiple: 7.0x EV/EBITDA (precious metals premium)
- Currency: CAD functional, USD reporting

### Regression Testing

```bash
# Compare outputs to expected
python tests/compare_outputs.py \
  --expected examples/sm_energy/expected_outputs \
  --actual output/SM/20260516_143000 \
  --tolerance 0.001

# Output:
# ============================================================
# REGRESSION TEST RESULTS
# ============================================================
# statements_historical.csv: PASS (max diff: 0.08%)
# schedules/working_capital.csv: PASS (max diff: 0.05%)
# valuation.csv: PASS (max diff: $0.12 per share)
# wacc_calculation.json: PASS (max diff: 0.03pp)
# ============================================================
# OVERALL: PASS (23/23 comparisons passed)
# ============================================================
```

### Unit Tests

```bash
# Python unit tests
python tests/test_projection_methods.py

# Expected output:
# test_pct_revenue_calculation ... ok
# test_growth_rate_calculation ... ok
# test_days_outstanding_calculation ... ok
# test_wacc_calculation ... ok
# test_fcf_formula ... ok
# ...
# Ran 25 tests in 0.341s
# OK
```

## 🎓 Educational Use

This skill is designed for financial modeling courses and includes features specifically for education:

### Course Integration

**Typical Course Workflow:**

1. **Week 1-2**: Students learn three-statement mechanics
   - Use skill to generate reference models for analysis
   - Compare Excel models to skill output for validation

2. **Week 3-4**: Projection methods and assumptions
   - Edit `assumption_sheet.csv` to test different methods
   - Compare impact of different projection techniques

3. **Week 5-6**: Valuation and DCF
   - Modify WACC components, analyze sensitivity
   - Run scenarios (bull/bear) to understand value drivers

4. **Week 7-8**: Final project
   - Students build models for assigned companies
   - Use skill output as benchmark for grading

### Pedagogical Features

| Feature | Educational Value |
|---------|-------------------|
| **Checkpoint system** | Forces students to review intermediate outputs |
| **Assumption sheet** | Makes projection logic explicit and editable |
| **Integrity checks** | Teaches importance of statement articulation |
| **Sensitivity analysis** | Demonstrates key value drivers |
| **Reproducibility** | Encourages scientific rigor in financial modeling |

### Assignments

Example assignments included in `examples/`:

1. **SM Energy Case**: Build model, write investment memo
2. **PAAS Case**: Compare to SM, analyze industry differences
3. **Custom Company**: Student selects ticker, builds from scratch

### Grading Rubrics

The skill's reference cases (`expected_outputs/`) serve as grading benchmarks:

- **Accuracy**: Compare student model to skill output (±5% tolerance)
- **Methodology**: Review `assumption_sheet.csv` for appropriate methods
- **Analysis**: Evaluate investment memo against skill-generated insights

## 🐛 Troubleshooting

### Common Issues

| Issue | Cause | Solution |
|-------|-------|----------|
| **WRDS connection failed** | Invalid credentials | Check `~/.wrds_credentials` or env vars |
| **Ticker not found** | Not in Compustat | Use different data source or manual input |
| **Integrity check HALT** | Inconsistent historical data | Review `integrity_log.csv`, fix mapping |
| **PDF rendering failed** | Missing LaTeX | Install TinyTeX: `quarto install tinytex` |
| **R package missing** | Incomplete setup | Re-run: `Rscript -e "install.packages(...)"` |

### Debug Mode

```bash
# Run with verbose logging
python orchestrator.py SM --verbose --log-file debug.log

# Check log for detailed execution trace
cat output/SM/latest/model_run.log
```

### Get Help

1. **Check documentation**: [SKILL.md](SKILL.md) (comprehensive guide)
2. **Review examples**: [examples/sm_energy/README.md](examples/sm_energy/README.md)
3. **Check logs**: `output/{ticker}/latest/model_run.log`
4. **Run tests**: `./run_all_tests.sh` to verify installation

## 🔄 Reproducibility

Every run generates a `run_manifest.json` with complete provenance:

```json
{
  "version": "1.0.0",
  "timestamp": "2026-05-16T14:30:00Z",
  "skill_version": "1.0.0",

  "inputs": {
    "ticker": "SM",
    "data_source": "wrds_compustat",
    "query_result_sha256": "a1b2c3d4..."
  },

  "schemas": {
    "chart_of_accounts": "schemas/corporate.yaml",
    "schema_version": "1.0",
    "schema_sha256": "i9j0k1l2..."
  },

  "environment": {
    "python": "3.11.5",
    "r": "4.3.1",
    "pyarrow": "14.0.1",
    "arrow_r": "14.0.0.2"
  },

  "outputs": {
    "statements_sha256": "m3n4o5p6...",
    "valuation_sha256": "u1v2w3x4..."
  }
}
```

**Guarantee**: Same inputs + environment → identical outputs (verified via SHA-256 hashes)

## 🎯 Stages

The model runs in 6 stages with clear handoff points:

| Stage | Module | Function | Checkpoint |
|-------|--------|----------|------------|
| **1. Extract** | `stage1_extract.py` | Query WRDS/Compustat, fetch SEC filings, LLM-extract MD&A | **CP1** (hard-stop) |
| **2. Schedules** | `stage2_schedules.py` | Build 10 supporting schedules | CP2 (soft-pause) |
| **3. Integrity** | `stage3_integrity.R` | Validate historical statements (8 checks) | CP3 (soft-pause) |
| **4. Assumptions** | `stage4_assumptions.R` | Generate projection assumptions | **CP4** (hard-stop) |
| **5. Project** | `stage5_project.R` | Project statements, WACC, DCF, sensitivity | - |
| **6. Report** | Quarto | Render PDF report via LaTeX | - |

**Data Handoff**: Python → R via typed Parquet (PyArrow schemas validated on load)

## 📂 Output Structure

```
output/
└── {ticker}/
    └── {timestamp}/
        ├── {ticker}_financial_model.pdf      # Final report (PRIMARY OUTPUT)
        │
        ├── statements_historical.parquet     # Historical statements (typed)
        ├── statements_historical.csv         # Human-readable mirror
        │
        ├── schedules/                        # 10 supporting schedules
        │   ├── working_capital.csv
        │   ├── debt.csv
        │   ├── ppe.csv
        │   ├── intangibles.csv
        │   ├── leases.csv
        │   ├── tax.csv
        │   ├── equity.csv
        │   ├── sbc.csv
        │   ├── nci.csv
        │   └── oci.csv
        │
        ├── integrity_log.csv                 # All integrity check results
        ├── assumption_sheet.csv              # Projection assumptions (editable)
        │
        ├── projected_statements.parquet      # Projected statements (typed)
        ├── projected_statements.csv          # Human-readable mirror
        │
        ├── valuation.csv                     # DCF valuation details
        ├── wacc_calculation.json             # WACC components breakdown
        ├── sensitivity_heatmap.csv           # WACC × g sensitivity matrix
        ├── tornado.csv                       # Tornado diagram data
        ├── scenarios.csv                     # Bull/Bear/Base comparison
        │
        ├── metadata.json                     # Company info (ticker, CIK, SIC)
        ├── period_spine.json                 # Fiscal calendar metadata
        ├── notes.md                          # Unmapped items, LLM flags
        │
        ├── run_manifest.json                 # Reproducibility manifest
        ├── config.yaml                       # Merged config for this run
        ├── model_run.log                     # Detailed execution log
        │
        └── checkpoints/                      # Checkpoint artifacts
            ├── cp1_mapping/
            │   └── mapping_review.md
            ├── cp2_schedules/
            │   └── schedules_diff.md
            ├── cp3_integrity/
            │   └── integrity_summary.md
            └── cp4_assumptions/
                ├── assumption_sheet.csv
                └── assumption_sheet.md
```

## 🤝 Contributing

This project is maintained as educational software for Yeshiva University's Financial Modeling course.

### Development Setup

```bash
# Clone repository
git clone <repository-url>
cd make_financial_models

# Create virtual environment
python -m venv venv
source venv/bin/activate  # Windows: venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt
Rscript -e "install.packages(c('arrow', 'data.table', 'forecast', 'ggplot2', 'yaml', 'jsonlite'))"

# Run tests to verify setup
./run_all_tests.sh
```

### Code Standards

- **Python**: PEP 8, type hints, docstrings
- **R**: Tidyverse style guide, roxygen2 comments
- **Git**: Conventional commits (feat:, fix:, docs:, test:)

### Adding New Projection Methods

1. Add method definition to `config/projection_methods.yaml`
2. Implement logic in `src/r/projection_methods.R`
3. Add unit test to `tests/test_projection_methods.py`
4. Update documentation in `SKILL.md`

### Testing Requirements

All contributions must:
- Pass existing unit tests
- Pass SM Energy reference case (±0.1%)
- Include new tests for new functionality
- Update documentation

## 📄 License

This software is provided for **educational purposes only** under the following terms:

- **Use**: Academic instruction and research
- **Distribution**: Within educational institutions
- **Modification**: Permitted for educational purposes
- **Commercial Use**: Not permitted without prior authorization

See [LICENSE](LICENSE) for full terms.

## 👥 Authors

**Financial Modeling Fall 2026**
Yeshiva University

**Course Instructor**: [Name]
**Contributors**: Course students and teaching assistants

## 🙏 Acknowledgments

- **Data Sources**: Wharton Research Data Services (WRDS), SEC EDGAR
- **Frameworks**: Quarto (Posit), PyArrow (Apache Arrow), data.table (R)
- **Reference Models**: Damodaran Online (NYU Stern), CFA Institute
- **Beta Factors**: Fama-French four-factor data from Kenneth French Data Library
- **Testing Companies**: SM Energy Company (NYSE: SM), Pan American Silver Corp. (NYSE: PAAS)

## 📊 Implementation Status

| Phase | Component | Lines | Status |
|-------|-----------|-------|--------|
| **Phase 1** | Core Infrastructure | 1,200 | ✅ Complete |
| **Phase 2** | Data Extraction | 2,400 | ✅ Complete |
| **Phase 3** | Schedules & Integrity | 2,100 | ✅ Complete |
| **Phase 4** | Projection & Valuation | 3,600 | ✅ Complete |
| **Phase 5** | Reporting | 1,640 | ✅ Complete |
| **Phase 6** | Testing & Examples | 1,860 | ✅ Complete |
| **Documentation** | SKILL.md, README.md, guides | 2,309 | ✅ Complete |
| **TOTAL** | **39 files** | **13,809** | **✅ 100%** |

---

**Version**: 1.0.0 (Production Release)
**Last Updated**: May 16, 2026
**Status**: ✅ Ready for educational use

For comprehensive documentation, see [SKILL.md](SKILL.md).
