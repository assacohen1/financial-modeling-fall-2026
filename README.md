# Three-Statement Financial Model Skill

A comprehensive Claude skill for building three-statement financial models (Income Statement, Balance Sheet, Cash Flow Statement) with DCF valuation and publication-quality PDF reports.

## Overview

This skill constructs complete three-statement financial models from financial data sources, projects future periods using multiple methods, performs DCF valuation with industry-based WACC estimation, and generates LaTeX/PDF reports via Quarto.

**Key Features:**
- **Multi-source data extraction**: WRDS/Compustat (primary) → SEC EDGAR text (MD&A) → SEC XBRL (fallback)
- **10 supporting schedules**: Working capital, debt, PP&E, intangibles, leases, tax, equity, SBC, NCI, AOCI
- **8 integrity checks**: Balance sheet balance, cash flow reconciliation, and more
- **12+ projection methods**: Growth rates, pct-of-revenue, days outstanding, ARIMA, mean reversion, etc.
- **Industry/size-based WACC**: Fama-French four-factor model with lookups by SIC code and market cap
- **Checkpoint system**: Hard-stop approvals for mapping and assumptions, soft-pause for review
- **Full reproducibility**: SHA-256 hashing, versioned schemas, complete run manifest

## Quick Start

### Prerequisites

1. **Python 3.11+** with packages:
   ```bash
   pip install -r requirements.txt
   ```

2. **R 4.3+** with packages:
   ```R
   install.packages(c("arrow", "data.table", "forecast", "ggplot2", "yaml", "jsonlite"))
   ```

3. **Quarto** for PDF generation:
   ```bash
   # macOS (Homebrew)
   brew install quarto

   # Or download from: https://quarto.org/docs/get-started/
   ```

4. **Credentials Setup**

   See [CREDENTIALS_SETUP.md](CREDENTIALS_SETUP.md) for detailed instructions.

   **Quick Setup**:
   ```bash
   # Interactive setup (recommended)
   ./setup_credentials.sh

   # Or manually create .env file
   cp .env.example .env
   nano .env  # Fill in your credentials
   ```

### Basic Usage

```bash
# Run model for a ticker (e.g., SM Energy)
python orchestrator.py SM

# With custom config
python orchestrator.py SM --config my_config.yaml

# Auto-approve all checkpoints (for testing)
python orchestrator.py SM --checkpoint-approve-all

# Specify output directory
python orchestrator.py SM --output-dir ./models/sm_energy
```

### Checkpoint Workflow

The skill uses a checkpoint system with hard-stops and soft-pauses:

**Hard-Stop Checkpoints** (require approval):
- **CP1 - Mapping Confirmation**: After data extraction, review unmapped items and LLM-extracted flags
- **CP4 - Assumption Sign-Off**: After generating projection assumptions, review/edit before projection

**Soft-Pause Checkpoints** (auto-proceed in 5s):
- **CP2 - Schedules Summary**: Review schedules built and warnings
- **CP3 - Integrity Summary**: Review non-critical integrity warnings

```bash
# First run will stop at CP1
python orchestrator.py SM

# Review artifact: output/SM/20260515_143000/checkpoints/cp1_mapping/mapping_review.md

# Approve and continue
python orchestrator.py SM --checkpoint-approve cp1

# Later, review and edit assumption sheet
# Edit: output/SM/20260515_143000/checkpoints/cp4_assumptions/assumption_sheet.csv

# Approve and complete
python orchestrator.py SM --checkpoint-approve cp4
```

## Configuration

### WRDS Credentials

The skill reads WRDS credentials from one of these locations (checked in order):

1. **Environment variables** (recommended):
   ```bash
   export WRDS_USERNAME="your_username"
   export WRDS_PASSWORD="your_password"
   ```

2. **Configuration file**: `~/.wrds_credentials`
   ```
   username=your_username
   password=your_password
   ```

3. **Skill config**: `config/wrds_credentials.yaml` (development only, add to .gitignore)

### Custom Configuration

Create a YAML file to override defaults:

```yaml
# my_config.yaml
projection:
  horizon_years: 7
  terminal_growth_rate: 0.030

wacc:
  risk_free_rate: 0.050

integrity:
  bs_balance:
    tolerance_relative: 0.002  # Looser tolerance
```

Then run:
```bash
python orchestrator.py SM --config my_config.yaml
```

See `config/defaults.yaml` for all configurable options.

## Output Structure

```
output/
└── SM/
    └── 20260515_143000/
        ├── statements_historical.parquet      # Historical statements (typed)
        ├── statements_historical.csv          # Human-readable mirror
        ├── schedules/                         # 10 supporting schedules
        ├── integrity_log.csv                  # Integrity check results
        ├── assumption_sheet.csv               # Projection assumptions
        ├── projected_statements.parquet       # Projected statements
        ├── valuation.csv                      # DCF valuation results
        ├── sensitivity_heatmap.csv            # WACC × g sensitivity
        ├── tornado.csv                        # Tornado diagram data
        ├── scenarios.csv                      # Bull/Bear/Base scenarios
        ├── SM_financial_model.pdf             # Final report (15-25 pages)
        ├── run_manifest.json                  # Full reproducibility manifest
        ├── config.yaml                        # Merged config used for this run
        ├── model_run.log                      # Detailed log
        └── checkpoints/                       # Checkpoint artifacts
            ├── cp1_mapping/
            ├── cp2_schedules/
            ├── cp3_integrity/
            └── cp4_assumptions/
```

## Project Structure

```
make_financial_models/
├── orchestrator.py                   # Main entry point
├── src/
│   ├── python/                       # Python modules (Stages 1-2)
│   ├── r/                            # R scripts (Stages 3-5)
│   └── quarto/                       # Report template
├── schemas/                          # Chart of accounts, industry factors, Parquet schemas
├── config/                           # Default configuration, mapping files
├── examples/                         # Reference cases (SM Energy, PAAS)
└── tests/                            # Unit and integration tests
```

## Testing

Run reference case tests:

```bash
# SM Energy (primary reference case)
bash examples/sm_energy/run_test.sh

# PAAS (validation case)
bash examples/paas/run_test.sh

# Compare outputs to expected
python tests/compare_outputs.py \
  --expected examples/sm_energy/expected_outputs \
  --actual output/SM/latest \
  --tolerance 0.001
```

## Stages

The model runs in 6 stages:

1. **Extract & Standardize** (Python): Query WRDS/Compustat, fetch SEC filings, LLM-extract MD&A flags
2. **Build Schedules** (Python): Construct 10 supporting schedules
3. **Integrity Checks** (R): Validate historical statements (8 checks)
4. **Generate Assumptions** (R): Auto-generate projection assumptions with 12+ methods
5. **Project & Value** (R): Project statements, calculate WACC, run DCF, sensitivity analysis
6. **Generate Report** (Quarto): Render PDF report via LaTeX

## Reproducibility

Every run generates a `run_manifest.json` with:
- SHA-256 hash of source data
- Exact configuration used
- Schema versions
- Environment details (Python, R, package versions)
- Output hashes

Same inputs + environment → identical outputs.

## Documentation

- **SKILL.md**: Detailed skill documentation and user guide
- **config/defaults.yaml**: All configurable parameters with comments
- **examples/sm_energy/README.md**: Reference case walkthrough

## License

MIT License - see LICENSE file

## Authors

Financial Modeling Fall 2026 - Yeshiva University

## Version

0.1.0 (Initial Implementation)
