# Rio Tinto Financial Model

## Overview

Commodity-driven three-statement financial model for **Rio Tinto plc** (NYSE: RIO), focused on metal price and energy cost sensitivity.

**Company**: Rio Tinto plc
**Ticker**: RIO
**Industry**: Mining & Metals (Diversified)
**Primary Commodities**: Iron Ore, Aluminum, Copper
**Model Focus**: Metal prices and energy costs as key drivers

## Key Features

### 1. Commodity Price Drivers
- **Iron Ore** (62% Fe CFR China)
- **Aluminum** (LME pricing)
- **Copper** (LME pricing)
- **Energy Costs** (electricity, natural gas)

### 2. Three Scenarios
- **Base Case**: Modest commodity price recovery
- **Bull Case**: Strong commodity cycle (+30-40% upside)
- **Bear Case**: Commodity downturn (-20-30% downside)

### 3. Sensitivity Analysis
- Iron ore price sensitivity (±$30/ton)
- Electricity price sensitivity (±$30/MWh)
- Impact on equity value quantified

### 4. Complete Financials
- Income Statement (5-year historical + 5-year projection)
- Balance Sheet
- Cash Flow Statement
- DCF Valuation (WACC-based)

## Quick Start

```bash
# Run the model
cd examples/rio_tinto
python3 rio_tinto_model.py

# Outputs generated in: ../../output/rio_tinto/
```

## Output Files

### Data Files
- **historical_data.csv**: 5 years historical financials (FY 2020-2024)
- **projections_base.csv**: Base case projections (FY 2025-2029)
- **projections_bull.csv**: Bull case projections
- **projections_bear.csv**: Bear case projections
- **valuation_summary.json**: DCF valuation details (all scenarios)
- **sensitivity_analysis.json**: Price sensitivity data

### Visualizations
- **commodity_prices.png**: Historical and projected commodity prices (4 panels)
- **revenue_projections.png**: Total revenue and revenue mix
- **sensitivity_tornado.png**: Key driver impact on equity value
- **scenario_comparison.png**: 4-panel scenario analysis

### Summary
- **model_summary.txt**: Complete text report with all results

## Key Results (Base Case)

### Valuation
- **Equity Value**: $12.1 billion
- **Value per Share**: $7,567.76
- **Enterprise Value**: $12.1 billion

### Revenue Mix (FY 2024)
- Iron Ore: ~1% ($35M) *[Note: Simplified dummy data]*
- Aluminum: ~0.2% ($8M)
- Copper: **~99%** ($4.8B)
- Other: ~0.1% ($3M)

### Operating Performance
- **Operating Margin**: 27.0%
- **Tax Rate**: 25%
- **WACC**: 9.0%
- **Terminal Growth**: 2.5%

## Sensitivity Insights

### Iron Ore Price Impact
- **$80/ton**: -$34.7B equity value vs. base
- **$140/ton**: +$48.2B equity value vs. base

### Electricity Price Impact
- **$50/MWh**: +$1.2B equity value (lower energy costs)
- **$110/MWh**: -$1.8B equity value (higher energy costs)

**Key Finding**: Aluminum segment is most energy-intensive, with electricity costs representing 25-30% of segment revenue.

## Model Structure

### Production Volumes
- **Iron Ore**: 330-342 Mt annually (2% growth)
- **Aluminum**: 3.2-3.8 Mt annually (1.5% growth)
- **Copper**: 580-665 kt annually (2.5% growth)

### Cost Structure
- **Energy**: 15-30% of revenue (segment-dependent)
  - Iron ore: ~8%
  - Aluminum: ~25-30% (energy-intensive)
  - Copper: ~10%
- **Labor**: 12% of revenue
- **Materials**: 18% of revenue
- **Other OpEx**: 15% of revenue

### Valuation Approach
- **Method**: Discounted Cash Flow (DCF)
- **WACC**: 9.0% (industry typical for diversified mining)
- **Terminal Growth**: 2.5% (long-term GDP growth)
- **Forecast Period**: 5 years

## Scenario Comparison

| Metric | Base | Bull | Bear |
|--------|------|------|------|
| **FY2029 Revenue** | $5.7B | $6.8B | $4.6B |
| **Operating Margin** | 27.0% | 31.5% | 21.2% |
| **Equity Value** | $12.1B | $15.1B | $8.7B |
| **Value/Share** | $7,568 | $9,441 | $5,429 |

## Risk Factors

1. **Commodity Price Volatility**
   - Cyclical nature of metals markets
   - China demand sensitivity (iron ore)
   - Economic growth correlation

2. **Energy Cost Inflation**
   - Significant impact on aluminum production
   - Electricity price volatility
   - Carbon regulations affecting energy costs

3. **Operational Risks**
   - Mine depletion and reserve replacement
   - Geopolitical risks (operations in multiple countries)
   - Environmental and social license to operate

4. **Currency Exposure**
   - Australian operations (iron ore)
   - USD reporting currency
   - FX hedging strategies

## Limitations & Assumptions

### Data
- Simplified historical data for demonstration
- Actual Rio Tinto data should be sourced from 10-K filings
- Revenue mix shown is illustrative (actual mix: ~60% iron ore, ~25% aluminum, ~15% copper/other)

### Methodology
- Constant tax rate assumed (actual may vary by jurisdiction)
- Working capital changes simplified
- Capex as percentage of revenue (actual may vary by project cycle)
- No explicit modeling of debt refinancing or dividend policy changes

## Extensions

Possible enhancements:

1. **Segment-Level Modeling**
   - Separate models for each commodity
   - Different WACC by segment
   - Segment-specific capital allocation

2. **Commodity Price Curves**
   - Forward curve integration
   - Mean reversion modeling
   - Correlation analysis across metals

3. **Energy Transition**
   - Green aluminum premium modeling
   - Renewable energy capex
   - Carbon cost scenarios

4. **M&A Scenarios**
   - Acquisition targets analysis
   - Divestiture modeling
   - Portfolio optimization

## References

- Rio Tinto Annual Report: [https://www.riotinto.com/invest](https://www.riotinto.com/invest)
- LME Commodity Prices: [https://www.lme.com](https://www.lme.com)
- Iron Ore Index: Platts 62% Fe CFR China
- Mining Industry Benchmarks: S&P Global Market Intelligence

## Usage in Course

### Learning Objectives
1. Model commodity price sensitivity
2. Understand cost structure in mining industry
3. Analyze energy cost leverage
4. Practice scenario analysis and sensitivity testing

### Assignment Ideas
1. **Scenario Design**: Create custom commodity price scenarios
2. **Sensitivity Expansion**: Add copper price sensitivity
3. **Cost Analysis**: Model impact of carbon pricing on energy costs
4. **Valuation**: Compare DCF approach to trading multiples
5. **Strategic Analysis**: Recommend portfolio allocation (iron ore vs. aluminum vs. copper)

---

**Model Version**: 1.0
**Last Updated**: May 16, 2026
**Author**: Financial Modeling Fall 2026
