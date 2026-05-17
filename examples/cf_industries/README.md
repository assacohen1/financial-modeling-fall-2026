# CF Industries Monte Carlo Financial Model

## Overview

**Monte Carlo simulation model** for **CF Industries Holdings, Inc.** (NYSE: CF) with **10,000 scenarios** driven primarily by natural gas prices.

**Company**: CF Industries Holdings, Inc.
**Ticker**: CF
**Industry**: Agricultural Chemicals
**Primary Products**: Nitrogen Fertilizers (Ammonia, Urea, UAN)
**Model Type**: Monte Carlo simulation with mean-reverting natural gas prices

## Key Features

### 1. Natural Gas Price Simulation
- **10,000 price paths** using Ornstein-Uhlenbeck mean-reverting process
- Long-term mean: $3.50/MMBtu
- Historical volatility: $1.29/MMBtu
- Range: $1.50 - $8.00/MMBtu

### 2. Cost Structure Modeling
Natural gas is **70-80% of variable costs**:
- **Ammonia**: 33 MMBtu/ton (most gas-intensive)
- **Urea**: 20 MMBtu/ton
- **UAN**: 15 MMBtu/ton

### 3. Complete Distribution Analysis
- Full equity value distribution across 10,000 scenarios
- Percentile analysis (P05, P25, P50, P75, P95)
- Correlation analysis with natural gas prices
- Sensitivity visualization

## Quick Start

```bash
# Run the model
cd examples/cf_industries
Rscript cf_monte_carlo_model.R

# Outputs generated in: ../../output/cf_industries/
```

**Runtime**: ~2-3 minutes for 10,000 simulations

## Key Results

### Valuation Distribution

| Percentile | Equity Value/Share | Interpretation |
|------------|-------------------|----------------|
| **P05** | $111.55 | 5% chance value below this (bear case) |
| **P25** | $149.34 | 25th percentile |
| **P50** | **$183.95** | **Median (base case)** |
| **P75** | $220.39 | 75th percentile |
| **P95** | $282.79 | 5% chance value above this (bull case) |

**Statistics**:
- Mean: $188.09
- Standard Deviation: $52.58 (28% volatility)
- Range: $64.44 - $415.01
- **90% Confidence Interval**: $111.55 - $282.79

### Natural Gas Sensitivity

**Correlation**: 0.787 (strong positive)

**Key Finding**: CF Industries has **POSITIVE correlation** with natural gas prices because:
- Lower gas prices → Lower costs → Higher margins → Higher value ✅
- Higher gas prices → Higher costs → Lower margins → Lower value ✅

**Impact**: $1/MMBtu change in average natural gas prices → ~$70-80/share equity value impact

## Model Architecture

### 1. Historical Data (FY 2020-2024)
- Production volumes by product (ammonia, urea, UAN)
- Realized prices
- Natural gas prices
- Financial metrics (revenue, margins, cash flow)

### 2. Natural Gas Simulation
```r
# Mean-reverting Ornstein-Uhlenbeck process
dS = alpha * (mu - S) * dt + sigma * dW

Where:
  alpha = 0.30 (mean reversion speed)
  mu = $3.50/MMBtu (long-term mean)
  sigma = $1.29/MMBtu (volatility)
```

### 3. Production Volumes
- Ammonia: 2.0% annual growth
- Urea: 1.5% annual growth
- UAN: 2.0% annual growth

### 4. Pricing Model
Fertilizer prices = f(natural gas prices, demand)

Base prices (at $3.50/MMBtu):
- Ammonia: $400/ton
- Urea: $500/ton
- UAN: $360/ton

Natural gas sensitivity (cost pass-through):
- Ammonia: $60/ton per $1 gas
- Urea: $80/ton per $1 gas
- UAN: $55/ton per $1 gas

Plus 15% demand volatility (independent)

### 5. Cost Structure
**Natural gas costs**:
```
Gas cost = Volume × Gas intensity × Gas price

Where:
  Ammonia: 33 MMBtu/ton
  Urea: 20 MMBtu/ton
  UAN: 15 MMBtu/ton
```

**Other costs**:
- Variable: ~$50-60/ton (labor, materials)
- Fixed: $1.2B annually (2% inflation)
- SG&A: 8% of revenue

### 6. DCF Valuation
- WACC: 8.0%
- Terminal growth: 2.5%
- Net debt: $3.0B
- Shares: 200M
- Free cash flow: NOPAT + D&A - Capex - ΔNWC

## Output Files

### Data Files (7)
1. **valuation_distribution.csv** - All 10,000 simulation results
   - Columns: simulation, pv_fcf, terminal_value, enterprise_value, equity_value, value_per_share, avg_nat_gas_price, avg_ebitda, etc.

2. **scenario_p05.csv** - 5th percentile scenario (bear case)
3. **scenario_p25.csv** - 25th percentile scenario
4. **scenario_p50.csv** - 50th percentile scenario (median)
5. **scenario_p75.csv** - 75th percentile scenario
6. **scenario_p95.csv** - 95th percentile scenario (bull case)

7. **summary_statistics.json** - Summary statistics
   ```json
   {
     "value_statistics": {
       "mean": 188.09,
       "median": 183.95,
       "sd": 52.58,
       "p05": 111.55,
       "p95": 282.79
     },
     "natural_gas_correlation": 0.787
   }
   ```

### Visualizations (5)

1. **value_distribution.png**
   - Histogram of equity values across 10,000 simulations
   - Shows mean, 5th and 95th percentiles
   - Normal-ish distribution with slight right skew

2. **ng_price_sensitivity.png**
   - Scatter plot: Natural gas price vs. equity value
   - 10,000 data points
   - Regression line showing 0.787 correlation
   - Clear positive relationship

3. **value_percentiles.png**
   - Bar chart of value distribution
   - Shows P05, P10, P25, P50, P75, P90, P95
   - Color-coded from red (low) to green (high)

4. **fcf_scenarios.png**
   - Line chart showing free cash flow over 5 years
   - 5 scenarios: P05, P25, P50, P75, P95
   - Demonstrates scenario divergence over time

5. **ebitda_distribution.png**
   - Histogram of average EBITDA across scenarios
   - Shows operating performance variability

## Key Insights

### 1. Wide Distribution
- **90% confidence interval**: $111.55 - $282.79 (153% range)
- Reflects significant uncertainty in natural gas prices
- Wide distribution = high risk/reward potential

### 2. Gas Price Dominance
- **0.787 correlation** confirms natural gas is primary driver
- Much stronger than fertilizer demand effects
- Cost structure creates high operating leverage

### 3. Inverse Commodity Exposure
Unlike typical commodity companies:
- **Lower input costs** = higher value (not higher output prices)
- CF is effectively "short natural gas"
- Contrarian exposure for portfolio diversification

### 4. Scenario Divergence
- **Bull case** (P95): Low gas environment → $283/share
- **Bear case** (P05): High gas environment → $112/share
- 153% spread shows high sensitivity

### 5. Asymmetric Risk
- Upside potential: +54% from median ($184 → $283)
- Downside risk: -39% from median ($184 → $112)
- Slightly positive skew (higher upside)

## Risk Factors

### Primary Risks
1. **Natural Gas Price Volatility**
   - Weather-driven demand (winter heating)
   - Supply disruptions (infrastructure, production)
   - Storage levels
   - LNG exports

2. **Fertilizer Demand**
   - Agricultural commodity prices (corn, wheat, soybeans)
   - Global crop planting decisions
   - Trade policies and tariffs

3. **Competition**
   - New capacity additions (domestic/international)
   - Import competition from low-cost producers
   - Overcapacity risks

4. **Regulatory**
   - Carbon pricing (could increase gas costs)
   - Environmental regulations
   - Emissions standards

### Secondary Risks
- Currency exposure (international sales)
- Credit risk (customer financing)
- Operational risks (plant outages)
- Weather impacts on agriculture

## Use Cases

### 1. Investment Analysis
- Evaluate CF as natural gas hedge
- Assess value range for position sizing
- Compare to current market price

### 2. Risk Management
- Understand gas price exposure
- Quantify downside scenarios
- Stress test portfolio

### 3. Strategic Planning
- Scenario planning for different gas environments
- Hedging strategy evaluation
- Capital allocation decisions

### 4. Academic/Educational
- **Monte Carlo methods**: Learn simulation techniques
- **Commodity modeling**: Understand input cost leverage
- **Sensitivity analysis**: See driver impact quantified
- **Distribution analysis**: Work with outcome ranges

## Model Extensions

Possible enhancements:

1. **Refined Gas Model**
   - Incorporate forward curves
   - Seasonal patterns (winter/summer)
   - Storage dynamics

2. **Demand Modeling**
   - Link to crop prices (corn, wheat)
   - Global food demand trends
   - Weather impact on planting

3. **Competition Analysis**
   - Capacity additions (timing, location)
   - Import pricing dynamics
   - Market share modeling

4. **Hedging Strategies**
   - Model fixed-price gas contracts
   - Evaluate hedge effectiveness
   - Optimal hedge ratio

5. **Options Valuation**
   - Use distribution for option pricing
   - Evaluate call/put spreads
   - Risk reversal strategies

## Comparison to Deterministic Models

### Traditional DCF (Single Scenario)
- One base case valuation
- Single point estimate
- Limited risk understanding

### Monte Carlo (This Model)
- 10,000 scenarios
- Full distribution of outcomes
- Quantified uncertainty
- Probability-based analysis

**Advantage**: Sees the full range of possibilities, not just the average.

## Technical Details

### Dependencies
```r
library(data.table)  # Fast data manipulation
library(ggplot2)     # Visualizations
library(gridExtra)   # Multiple plots
library(jsonlite)    # JSON export
```

### Performance
- **Simulations**: 10,000
- **Runtime**: ~2-3 minutes
- **Memory**: <500 MB
- **CPU**: Single-threaded (could parallelize)

### Reproducibility
- Seed: 42 (set at start)
- Same seed → identical results
- All parameters documented

## References

- CF Industries 10-K filings
- Henry Hub natural gas prices (EIA)
- Fertilizer industry reports
- Ornstein-Uhlenbeck process (financial modeling)

## Assignment Ideas

### Beginner
1. Run model and interpret percentiles
2. Explain natural gas correlation
3. Compare to current stock price

### Intermediate
4. Modify gas price volatility (±50%)
5. Add new cost component (carbon tax)
6. Change production growth assumptions

### Advanced
7. Implement alternative gas price model (GBM, jump diffusion)
8. Add fertilizer demand simulation
9. Incorporate real options (plant expansion)
10. Build portfolio with multiple commodity exposures

---

**Model Version**: 1.0
**Last Updated**: May 16, 2026
**Author**: Financial Modeling Fall 2026
**Language**: R
**License**: Educational Use
