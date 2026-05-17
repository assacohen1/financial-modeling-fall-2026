# Quarto Report Generation Guide

## Overview

The Quarto report template (`src/quarto/report_template.qmd`) generates publication-quality PDF and HTML reports with complete financial analysis, valuation, and sensitivity analysis.

**Report Length**: ~15-25 pages (depending on data availability)

---

## Prerequisites

### 1. Install Quarto

**macOS**:
```bash
brew install quarto
```

**Linux**:
```bash
# Download from https://quarto.org/docs/get-started/
sudo dpkg -i quarto-*.deb  # Debian/Ubuntu
```

**Windows**:
Download installer from https://quarto.org/docs/get-started/

**Verify installation**:
```bash
quarto --version
# Should show: 1.4.x or higher
```

### 2. Install LaTeX (for PDF output)

Quarto requires a LaTeX distribution for PDF rendering.

**Option A: TinyTeX (Recommended - Lightweight)**:
```bash
quarto install tinytex
```

**Option B: Full TeX Live**:
- macOS: `brew install --cask mactex`
- Linux: `sudo apt-get install texlive-full`
- Windows: Download from https://www.tug.org/texlive/

### 3. Install R Packages

```r
install.packages(c(
  "data.table",
  "ggplot2",
  "knitr",
  "jsonlite",
  "scales",
  "gridExtra",
  "kableExtra"
))
```

---

## Quick Start

### Using the Helper Script (Recommended)

```bash
# Render report for output directory
./render_report.sh ./outputs/SM_2024-05-16 SM "SM Energy Company"

# Script will:
# 1. Verify Quarto installation
# 2. Check required data files exist
# 3. Load metadata (SIC, fiscal year end)
# 4. Render PDF report
# 5. Optionally render HTML version
```

**Arguments**:
1. `output_dir` - Directory with all generated files (required)
2. `ticker` - Company ticker symbol (default: "TICKER")
3. `company_name` - Full company name (default: "Company Name")

### Manual Rendering

```bash
# PDF only
quarto render src/quarto/report_template.qmd \
  --to pdf \
  --output "./outputs/SM_financial_model.pdf" \
  -P ticker:"SM" \
  -P output_dir:"./outputs/SM_2024-05-16" \
  -P company_name:"SM Energy Company"

# HTML only
quarto render src/quarto/report_template.qmd \
  --to html \
  --output "./outputs/SM_financial_model.html" \
  -P ticker:"SM" \
  -P output_dir:"./outputs/SM_2024-05-16" \
  -P company_name:"SM Energy Company"

# Both formats
quarto render src/quarto/report_template.qmd \
  --output-dir "./outputs" \
  -P ticker:"SM" \
  -P output_dir:"./outputs/SM_2024-05-16" \
  -P company_name:"SM Energy Company"
```

---

## Report Structure

The generated report contains the following sections:

### 1. Executive Summary (1 page)
- Company overview (ticker, SIC, industry)
- Historical performance metrics (revenue CAGR, EBITDA margin)
- Valuation summary (equity value, upside/downside vs current)
- Key flags from MD&A extraction

### 2. Data Sources & Methodology (1 page)
- Compustat query details
- SEC filings referenced
- Standardization approach
- Projection methodology overview
- Reproducibility (run manifest hash)

### 3. Historical Financial Analysis (3-4 pages)
- **Income Statement** table (5 years)
- **Balance Sheet** tables (assets, liabilities & equity)
- **Cash Flow Statement** table
- **Key Trends**: Revenue and margin charts
- **Working Capital Analysis**: DSO/DIO/DPO table and chart
- **Integrity Checks**: Summary table with pass/fail status

### 4. Projection Assumptions (2-3 pages)
- Assumption summary (total items, flagged items, methods used)
- Key assumptions table by statement
- Methods explained with parameters
- Flags highlighted for review

### 5. Projected Financials (3-4 pages)
- **Projected Income Statement** (last 3 historical + all projected)
- **Revenue & Margin Projection** charts
  - Revenue: Historical vs Projected line chart
  - Operating Margin: Trend with projection

### 6. Valuation (3-4 pages)
- **WACC Calculation**:
  - Component table (cost of equity, cost of debt, weights)
  - Fama-French four-factor loadings table
  - Industry and size category identification
- **DCF Valuation**:
  - Free cash flow table (EBIT → NOPAT → FCF)
  - Terminal value: Gordon Growth + Exit Multiple comparison
  - DCF summary table (PV FCF, PV TV, EV, adjustments, equity value per share)
- **Sensitivity Analysis**:
  - WACC × Terminal Growth heatmap (color-coded grid)
  - Tornado diagram (ranked driver sensitivity)

### 7. Scenario Analysis (1-2 pages)
- Bull/Base/Bear comparison table
- Scenario assumptions documented
- Bar chart visualization

### 8. Appendices
- **Appendix A**: run_manifest.json (full JSON)
- **Appendix B**: Complete integrity check log
- **Appendix C**: Software versions and environment

---

## Required Input Files

The report requires the following files in `output_dir`:

### Mandatory (Report will fail without these):
- `statements_historical.parquet` - Historical financial statements
- `metadata.json` - Company metadata (ticker, SIC, fiscal year end)

### Optional (Sections skipped if missing):
- `projected_statements.parquet` - Projected financials
- `valuation.json` - DCF valuation results
- `wacc_calculation.json` - WACC calculation
- `sensitivity_analysis.json` - Sensitivity results (heatmap, tornado, scenarios)
- `schedule_working_capital.csv` - Working capital schedule
- `integrity_log.csv` - Integrity check results
- `run_manifest.json` - Reproducibility manifest
- `checkpoints/cp4_assumptions/assumption_sheet.csv` - Projection assumptions

---

## Customization

### Modify Report Parameters

Edit parameters in YAML header of `report_template.qmd`:

```yaml
params:
  ticker: "SM"
  output_dir: "./outputs"
  company_name: "SM Energy Company"
  sic_code: 1311
  fiscal_year_end: "2024-12-31"
```

### Customize Styling

#### Colors

Edit color palette in R code chunks:
```r
# Current colors
Historical = "#2C3E50"  # Dark blue-gray
Projected = "#3498DB"   # Bright blue
Bear = "#E74C3C"        # Red
Base = "#3498DB"        # Blue
Bull = "#27AE60"        # Green
```

#### Fonts

Add to LaTeX header in YAML:
```yaml
include-in-header:
  text: |
    \usepackage{helvet}
    \renewcommand{\familydefault}{\sfdefault}
```

#### Page Margins

Modify geometry in YAML:
```yaml
geometry:
  - margin=0.75in  # Narrower margins
  - top=1in
  - bottom=1in
```

### Add Custom Sections

Create new R code chunks in the `.qmd` file:

```markdown
## Custom Analysis

```{r custom-section}
# Your custom R code here
custom_data <- ...

ggplot(custom_data, aes(...)) + ...
```

Custom narrative text here.
```

---

## Troubleshooting

### "Quarto not found"

```bash
# Check installation
which quarto

# If not found, reinstall
brew install quarto  # macOS
```

### "LaTeX not found" or "! pdflatex not found"

```bash
# Install TinyTeX
quarto install tinytex

# Or check existing installation
which pdflatex
```

### "R package 'X' not found"

```r
# Install missing packages
install.packages("kableExtra")  # or whichever is missing
```

### "statements_historical.parquet not found"

Make sure you've run Stage 1 (extraction) first:
```bash
python orchestrator.py --ticker SM --stage extract
```

### Rendering hangs on "rendering report_template.qmd"

- Check R code chunks for infinite loops or errors
- Run individual chunks in RStudio to debug
- Check that all required data files exist

### PDF looks different from expected

- Ensure LaTeX packages are up to date: `tlmgr update --all`
- Check console output for warnings about missing fonts or packages
- Try rendering HTML first to isolate LaTeX-specific issues

### Charts not appearing in PDF

- Verify ggplot2 and dependencies are installed
- Check that data files contain the expected fields
- Look for R errors in console output during rendering

---

## Output Quality

### PDF Specifications
- **Format**: Letter (8.5" × 11")
- **Margins**: 1 inch all sides
- **Font**: 11pt body text
- **Tables**: Booktabs style with striping
- **Charts**: High-resolution (300 DPI)
- **TOC**: 2-level depth with page numbers

### File Sizes
- **PDF**: ~1-3 MB (depending on number of charts)
- **HTML**: ~500KB-1MB (self-contained with embedded CSS/JS)

---

## Advanced Usage

### Batch Rendering Multiple Reports

```bash
#!/bin/bash
# render_batch.sh

TICKERS=("SM" "PAAS" "XOM")
for ticker in "${TICKERS[@]}"; do
    echo "Rendering $ticker..."
    ./render_report.sh "./outputs/${ticker}_2024-05-16" "$ticker"
done
```

### Render from R Console

```r
quarto::quarto_render(
  "src/quarto/report_template.qmd",
  output_format = "pdf",
  output_file = "SM_financial_model.pdf",
  execute_params = list(
    ticker = "SM",
    output_dir = "./outputs/SM_2024-05-16",
    company_name = "SM Energy Company"
  )
)
```

### Custom Output Directory

```bash
# Render to specific location
quarto render src/quarto/report_template.qmd \
  --output /path/to/custom/location/report.pdf \
  -P output_dir:"./outputs/SM_2024-05-16" \
  -P ticker:"SM"
```

---

## Integration with Orchestrator

The orchestrator can automatically render reports after valuation:

```python
# In orchestrator.py
if args.stage in ['all', 'report']:
    logger.info("Stage 6: Generating report")

    render_cmd = [
        './render_report.sh',
        str(output_dir),
        ticker,
        company_name
    ]

    result = subprocess.run(render_cmd, capture_output=True, text=True)

    if result.returncode == 0:
        logger.info("✓ Report generated successfully")
    else:
        logger.error(f"Report generation failed: {result.stderr}")
```

---

## Further Reading

- **Quarto Documentation**: https://quarto.org/docs/guide/
- **R Markdown**: https://rmarkdown.rstudio.com/
- **knitr**: https://yihui.org/knitr/
- **ggplot2**: https://ggplot2.tidyverse.org/

---

*Last updated: 2026-05-16*
