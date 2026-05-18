# Peabody Energy (BTU) Monte Carlo Financial Model

## Company Overview

**Peabody Energy Corporation** (NYSE: BTU) is one of the world's largest pure-play coal producers, headquartered in St. Louis and founded in 1883. The company operates thermal and metallurgical coal mines across the United States and Australia.

## Key Themes Analyzed

This model captures two critical themes from the BTU analysis conversation:

### Theme 1: Centurion Mine Impact on Income and Capex

The **Centurion mine** is Peabody's strategic pivot from thermal to metallurgical coal:

| Metric | Value |
|--------|-------|
| Location | Bowen Basin, Queensland, Australia |
| Coal Type | Premium Hard Coking Coal (HCC) |
| 2026 Production | 3.5 million tonnes |
| Target Production (2028+) | 4.7 million tonnes |
| Operating Cost | $105/tonne |
| Mine Life | 25+ years |
| NPV at $225/tonne PLV | $2.1 billion |

**Capex Cliff**: As Centurion development completes, capex drops from ~$250M (peak) to ~$30M (sustaining), creating a significant free cash flow tailwind.

**EBITDA Contribution**: At steady state, Centurion is expected to contribute ~50-60% of consolidated EBITDA.

### Theme 2: Financial Risk Factors

| Risk Factor | Description | Model Treatment |
|-------------|-------------|-----------------|
| **Coal Price Volatility** | High beta to PLV benchmark | Mean-reverting O-U process with 40% volatility |
| **Operating Leverage** | High fixed costs accelerate losses in downturns | 74% valuation volatility reflects this |
| **Reclamation Liability** | $847M ARO (prefunded) | Included in equity value bridge |
| **Single-Mine Concentration** | Centurion ~50-60% of EBITDA | Tracked as separate metric |
| **Capital Markets Access** | ESG restrictions on coal lending | 12% WACC (ESG premium) |

## Model Architecture

### Statistical Drivers

- **Thermal Coal Prices (Newcastle)**: Mean-reverting Ornstein-Uhlenbeck process
- **Metallurgical Coal Prices (PLV HCC)**: Correlated mean-reverting process
- **Correlation**: 55% between thermal and met coal prices

### Simulation Parameters

| Parameter | Value |
|-----------|-------|
| Number of Simulations | 10,000 |
| Projection Horizon | 5 years (2026-2030) |
| WACC | 12.0% |
| Terminal Growth | 0.0% (secular decline) |

## Results Summary

### Valuation Distribution

| Metric | Value |
|--------|-------|
| Mean Equity Value/Share | $78.52 |
| Median Equity Value/Share | $65.25 |
| 90% Confidence Interval | $11.26 - $191.60 |
| Volatility | 74.4% |

### Price Sensitivities

| Driver | Correlation to Equity Value |
|--------|----------------------------|
| Met Coal Price (PLV) | 0.917 |
| Thermal Coal Price (Newcastle) | 0.749 |

The dominant correlation to met coal confirms Centurion's importance as the key value driver.

## Files

| File | Description |
|------|-------------|
| `btu_monte_carlo_model.py` | Python Monte Carlo simulation model |
| `btu_report.qmd` | Quarto document for PDF/HTML report generation |
| `btu_report.pdf` | Publication-quality PDF report |
| `btu_report.html` | Self-contained HTML report |
| `Conversation_about_BTU.pdf` | Source analysis conversation |

## Output Files (in ../../output/btu/)

| File | Description |
|------|-------------|
| `valuation_distribution.csv` | All 10,000 simulation results |
| `summary_statistics.json` | Statistical analysis |
| `scenario_p05.csv` - `scenario_p95.csv` | Percentile scenario details |
| `equity_value_distribution.png` | Valuation distribution chart |
| `met_price_sensitivity.png` | Met coal sensitivity analysis |
| `thermal_price_sensitivity.png` | Thermal coal sensitivity |
| `coal_price_matrix.png` | Combined price impact |
| `centurion_contribution.png` | Single-mine concentration analysis |

## Running the Model

```bash
# Run Monte Carlo simulation
cd examples/BTU
python btu_monte_carlo_model.py

# Generate PDF/HTML reports
quarto render btu_report.qmd --to pdf
quarto render btu_report.qmd --to html
```

## Key Insights

1. **Met coal dominates valuation**: 0.917 correlation means Centurion's economics drive equity value
2. **High volatility (74%)**: Reflects operating leverage and commodity price uncertainty
3. **Wide outcome range**: P05 ($11) to P95 ($192) shows significant downside and upside
4. **Centurion concentration risk**: Single-mine execution issues become equity-level events
5. **Capex cliff tailwind**: FCF improves significantly as development capex declines

## Limitations

### Modeled
- Coal prices (mean-reverting)
- Centurion ramp-up schedule
- Segment-level decline rates
- Reclamation liability

### Not Modeled
- Operational disruptions at Centurion
- Queensland royalty regime changes
- Capital markets access constraints
- Geopolitical events
- ESG-driven stranded asset risk

---

*Model: Peabody Energy (BTU) Monte Carlo Financial Model v1.0*

*Financial Modeling Fall 2026, Yeshiva University*
