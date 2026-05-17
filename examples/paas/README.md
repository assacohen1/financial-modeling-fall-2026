# PAAS Validation Case

## Overview

Validation case for testing the three-statement financial model skill on a different industry.

**Company**: Pan American Silver Corp.
**Ticker**: PAAS
**SIC Code**: 1040 (Gold and Silver Ores)
**Industry**: Precious Metals Mining
**Fiscal Year End**: December 31

## Purpose

PAAS serves as a validation case to ensure the skill generalizes beyond the primary SM Energy reference case:

1. **Different Industry**: Metals & mining vs. O&G E&P
2. **International Operations**: Tests currency handling (CAD/USD)
3. **Asset Impairments**: Common in mining, tests MD&A extraction
4. **Different Risk Profile**: Lower beta than O&G, tests WACC calculation

## Quick Start

```bash
# Run validation test
cd examples/paas
./run_test.sh cached
```

## Key Differences from SM Energy

| Aspect | SM Energy | PAAS |
|--------|-----------|------|
| **Industry** | O&G E&P (SIC 1311) | Metals Mining (SIC 1040) |
| **Beta (Mkt)** | 1.15-1.35 | 1.20-1.40 |
| **Capex Intensity** | 35-50% | 40-60% (exploration heavy) |
| **Working Capital** | Low inventory | Moderate inventory (ore stockpiles) |
| **Impairments** | Occasional (price crashes) | Frequent (reserve write-downs) |
| **Currency** | USD | CAD functional, USD reporting |

## Expected Results

### WACC
- **Industry**: Gold and Silver Ores
- **Size**: Large (market cap >$2B)
- **Expected WACC**: 7-11%
- **Beta (Mkt)**: 1.20-1.40 (commodity exposure)

### Valuation
- **Exit Multiple**: 7.0x EV/EBITDA (higher than O&G due to gold premium)
- **Terminal Growth**: 2.5% (similar to SM)

### Flags
- Expect impairment charges in MD&A extraction
- Currency translation adjustments in OCI

## Usage

Same as SM Energy reference case - see `../sm_energy/README.md` for detailed instructions.

---

*This is a simplified validation case. For full testing, use SM Energy.*
