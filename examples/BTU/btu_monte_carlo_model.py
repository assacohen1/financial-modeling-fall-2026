"""
Peabody Energy (BTU) Monte Carlo Financial Model - V3 (Calibrated)
===================================================================

Calibrated to match actual FY2025 results:
- FY2025 Revenue: $3.9B
- FY2025 EBITDA: $304M (7.8% margin)
- Current stock price: ~$24/share
- Market cap: ~$3B

Key Themes:
1. Centurion mine impact on income and capex trajectory
2. Financial risks: operating leverage, reclamation, coal price volatility
"""

import numpy as np
import pandas as pd
import json
from pathlib import Path
from typing import Dict, List, Tuple
import matplotlib.pyplot as plt
import seaborn as sns
from dataclasses import dataclass


@dataclass
class BTUModelParameters:
    """Model parameters calibrated to actual results"""

    # Simulation parameters
    n_simulations: int = 10000
    n_years: int = 5
    base_year: int = 2025
    random_seed: int = 42

    # ========================================
    # COAL PRICES (Current market levels)
    # ========================================
    thermal_start_price: float = 120.0
    thermal_long_term_mean: float = 105.0
    thermal_mean_reversion_speed: float = 0.30
    thermal_volatility: float = 0.32
    thermal_price_floor: float = 65.0

    met_start_price: float = 200.0
    met_long_term_mean: float = 190.0
    met_mean_reversion_speed: float = 0.25
    met_volatility: float = 0.38
    met_price_floor: float = 130.0

    price_correlation: float = 0.55

    # ========================================
    # CENTURION MINE (Key Theme 1)
    # ========================================
    centurion_production_2026: float = 3.2
    centurion_production_2027: float = 4.2
    centurion_production_target: float = 4.7
    centurion_cost_per_tonne: float = 108.0
    centurion_realization_rate: float = 0.80

    # ========================================
    # SEABORNE METALLURGICAL (ex-Centurion)
    # ========================================
    seaborne_met_production_base: float = 6.0
    seaborne_met_cost_per_tonne: float = 118.0
    seaborne_met_realization_rate: float = 0.73
    seaborne_met_decline_rate: float = 0.01

    # ========================================
    # SEABORNE THERMAL (NSW)
    # ========================================
    seaborne_thermal_production_base: float = 10.0
    seaborne_thermal_decline_rate: float = 0.03
    seaborne_thermal_cost_per_tonne: float = 68.0
    seaborne_thermal_realization_rate: float = 0.90

    # ========================================
    # QUEENSLAND ROYALTIES (Calibrated)
    # ========================================
    qld_base_royalty_rate: float = 0.075
    qld_tier1_threshold: float = 175.0
    qld_tier1_rate: float = 0.15
    qld_tier2_threshold: float = 225.0
    qld_tier2_rate: float = 0.25

    # ========================================
    # POWDER RIVER BASIN
    # ========================================
    prb_production_base: float = 72.0
    prb_decline_rate: float = 0.06
    prb_price_per_ton: float = 14.50
    prb_cost_per_ton: float = 11.80
    prb_royalty_rate: float = 0.125

    # ========================================
    # OTHER US THERMAL
    # ========================================
    other_us_production_base: float = 11.0
    other_us_decline_rate: float = 0.04
    other_us_price_per_ton: float = 50.0
    other_us_cost_per_ton: float = 40.0

    # ========================================
    # CORPORATE COSTS
    # ========================================
    sga_base: float = 165.0
    other_corporate: float = 35.0
    trading_pnl_base: float = 20.0

    # ========================================
    # CAPEX
    # ========================================
    centurion_capex_2026: float = 100.0
    centurion_capex_2027: float = 50.0
    centurion_capex_steady: float = 25.0
    sustaining_capex_base: float = 125.0  # Lower sustaining capex

    # ========================================
    # FINANCIAL PARAMETERS
    # ========================================
    tax_rate: float = 0.22
    wacc: float = 0.115  # 11.5% - still high for coal but market-implied
    terminal_growth_rate: float = 0.00  # Zero growth (not negative)
    terminal_multiple_cap: float = 5.5  # Market pricing ~6x EV/EBITDA

    # ========================================
    # BALANCE SHEET
    # ========================================
    cash_start: float = 580.0
    restricted_cash: float = 815.0
    debt_start: float = 344.0
    interest_rate: float = 0.065

    # Reclamation
    reclamation_liability: float = 847.0
    reclamation_accretion_rate: float = 0.04
    reclamation_annual_spend: float = 50.0

    shares_outstanding_mm: float = 125.0


class PeabodyEnergyModel:
    """Monte Carlo model for BTU - Calibrated version"""

    def __init__(self, params: BTUModelParameters = None):
        self.params = params if params else BTUModelParameters()
        np.random.seed(self.params.random_seed)
        self.simulation_results = []

    def _simulate_coal_prices(self) -> Tuple[np.ndarray, np.ndarray]:
        """Simulate coal prices using correlated O-U processes."""
        n_sim = self.params.n_simulations
        n_years = self.params.n_years

        thermal_prices = np.zeros((n_sim, n_years))
        met_prices = np.zeros((n_sim, n_years))

        thermal_prices[:, 0] = self.params.thermal_start_price
        met_prices[:, 0] = self.params.met_start_price

        for t in range(1, n_years):
            z1 = np.random.standard_normal(n_sim)
            z2 = np.random.standard_normal(n_sim)
            rho = self.params.price_correlation
            z_met = rho * z1 + np.sqrt(1 - rho**2) * z2

            thermal_drift = self.params.thermal_mean_reversion_speed * (
                self.params.thermal_long_term_mean - thermal_prices[:, t-1])
            thermal_shock = self.params.thermal_volatility * z1
            thermal_prices[:, t] = np.maximum(
                thermal_prices[:, t-1] + thermal_drift + thermal_prices[:, t-1] * thermal_shock,
                self.params.thermal_price_floor)

            met_drift = self.params.met_mean_reversion_speed * (
                self.params.met_long_term_mean - met_prices[:, t-1])
            met_shock = self.params.met_volatility * z_met
            met_prices[:, t] = np.maximum(
                met_prices[:, t-1] + met_drift + met_prices[:, t-1] * met_shock,
                self.params.met_price_floor)

        return thermal_prices, met_prices

    def _calc_qld_royalty(self, benchmark_price: float, volume: float) -> float:
        """Calculate Queensland royalty."""
        base_royalty = benchmark_price * volume * self.params.qld_base_royalty_rate

        progressive = 0.0
        if benchmark_price > self.params.qld_tier1_threshold:
            tier1_excess = min(benchmark_price - self.params.qld_tier1_threshold,
                              self.params.qld_tier2_threshold - self.params.qld_tier1_threshold)
            progressive += tier1_excess * volume * self.params.qld_tier1_rate

        if benchmark_price > self.params.qld_tier2_threshold:
            tier2_excess = benchmark_price - self.params.qld_tier2_threshold
            progressive += tier2_excess * volume * self.params.qld_tier2_rate

        return base_royalty + progressive

    def _get_centurion_volume(self, year_idx: int) -> float:
        """Centurion production schedule."""
        if year_idx == 0:
            return self.params.centurion_production_2026
        elif year_idx == 1:
            return self.params.centurion_production_2027
        return self.params.centurion_production_target

    def _calc_segment_financials(self, year_idx: int, thermal_price: float, met_price: float) -> Dict:
        """Calculate segment financials."""

        # CENTURION
        cent_vol = self._get_centurion_volume(year_idx)
        cent_realized = met_price * self.params.centurion_realization_rate
        cent_rev = cent_vol * cent_realized
        cent_opex = cent_vol * self.params.centurion_cost_per_tonne
        cent_royalty = self._calc_qld_royalty(met_price, cent_vol)
        cent_ebitda = cent_rev - cent_opex - cent_royalty

        # SEABORNE MET (ex-Centurion)
        sm_vol = self.params.seaborne_met_production_base * (1 - self.params.seaborne_met_decline_rate) ** year_idx
        sm_realized = met_price * self.params.seaborne_met_realization_rate
        sm_rev = sm_vol * sm_realized
        sm_opex = sm_vol * self.params.seaborne_met_cost_per_tonne
        sm_royalty = self._calc_qld_royalty(met_price * 0.85, sm_vol)
        sm_ebitda = sm_rev - sm_opex - sm_royalty

        # SEABORNE THERMAL
        st_vol = self.params.seaborne_thermal_production_base * (1 - self.params.seaborne_thermal_decline_rate) ** year_idx
        st_realized = thermal_price * self.params.seaborne_thermal_realization_rate
        st_rev = st_vol * st_realized
        st_opex = st_vol * self.params.seaborne_thermal_cost_per_tonne
        st_royalty = st_rev * 0.08
        st_ebitda = st_rev - st_opex - st_royalty

        # PRB
        prb_vol = self.params.prb_production_base * (1 - self.params.prb_decline_rate) ** year_idx
        prb_price = self.params.prb_price_per_ton * (1.015) ** year_idx
        prb_cost = self.params.prb_cost_per_ton * (1.02) ** year_idx
        prb_rev = prb_vol * prb_price
        prb_opex = prb_vol * prb_cost
        prb_royalty = prb_rev * self.params.prb_royalty_rate
        prb_ebitda = prb_rev - prb_opex - prb_royalty

        # OTHER US
        ou_vol = self.params.other_us_production_base * (1 - self.params.other_us_decline_rate) ** year_idx
        ou_price = self.params.other_us_price_per_ton * (1.02) ** year_idx
        ou_cost = self.params.other_us_cost_per_ton * (1.025) ** year_idx
        ou_rev = ou_vol * ou_price
        ou_opex = ou_vol * ou_cost
        ou_royalty = ou_rev * 0.08
        ou_ebitda = ou_rev - ou_opex - ou_royalty

        # TOTALS
        total_rev = cent_rev + sm_rev + st_rev + prb_rev + ou_rev
        segment_ebitda = cent_ebitda + sm_ebitda + st_ebitda + prb_ebitda + ou_ebitda

        # Corporate costs
        sga = self.params.sga_base * (1.025) ** year_idx
        trading = self.params.trading_pnl_base * np.random.uniform(0.3, 1.7)

        total_ebitda = segment_ebitda - sga - self.params.other_corporate + trading

        cent_share = cent_ebitda / segment_ebitda if segment_ebitda > 0 else 0

        return {
            'year': self.params.base_year + year_idx + 1,
            'thermal_price': thermal_price,
            'met_price': met_price,
            'centurion_volume': cent_vol,
            'centurion_ebitda': cent_ebitda,
            'centurion_share': cent_share,
            'seaborne_met_ebitda': sm_ebitda,
            'seaborne_thermal_ebitda': st_ebitda,
            'prb_volume': prb_vol,
            'prb_ebitda': prb_ebitda,
            'other_us_ebitda': ou_ebitda,
            'total_revenue': total_rev,
            'segment_ebitda': segment_ebitda,
            'sga': sga,
            'total_ebitda': total_ebitda,
            'ebitda_margin': total_ebitda / total_rev if total_rev > 0 else 0,
        }

    def _calc_full_financials(self, year_idx: int, seg: Dict,
                              prev_cash: float, prev_debt: float, prev_recl: float) -> Dict:
        """Calculate full financials."""
        cash = prev_cash if prev_cash else self.params.cash_start
        debt = prev_debt if prev_debt else self.params.debt_start
        recl = prev_recl if prev_recl else self.params.reclamation_liability

        # Capex
        if year_idx == 0:
            cent_capex = self.params.centurion_capex_2026
        elif year_idx == 1:
            cent_capex = self.params.centurion_capex_2027
        else:
            cent_capex = self.params.centurion_capex_steady

        sust_capex = self.params.sustaining_capex_base
        total_capex = cent_capex + sust_capex

        # D&A, interest, reclamation
        da = seg['total_revenue'] * 0.09
        interest = debt * self.params.interest_rate
        recl_accr = recl * self.params.reclamation_accretion_rate
        recl_spend = self.params.reclamation_annual_spend
        recl = recl + recl_accr - recl_spend

        # Tax
        ebit = seg['total_ebitda'] - da
        ebt = ebit - interest - recl_accr
        tax = max(0, ebt * self.params.tax_rate)
        net_income = ebt - tax

        # FCF
        fcf = seg['total_ebitda'] - tax - total_capex - interest - recl_spend

        # Cash management
        cash = cash + fcf
        if cash < 100:
            debt += (100 - cash)
            cash = 100
        elif cash > 400 and debt > 100:
            paydown = min(cash - 300, debt - 100)
            debt -= paydown
            cash -= paydown

        return {
            **seg,
            'depreciation': da,
            'interest': interest,
            'recl_accretion': recl_accr,
            'ebit': ebit,
            'ebt': ebt,
            'tax': tax,
            'net_income': net_income,
            'capex': total_capex,
            'fcf': fcf,
            'cash': cash,
            'debt': debt,
            'reclamation': recl,
        }

    def _calc_valuation(self, financials: List[Dict]) -> Dict:
        """DCF valuation."""
        fcfs = [f['fcf'] for f in financials]

        # Terminal value
        final_fcf = fcfs[-1]
        if final_fcf > 0:
            tv = final_fcf * (1 + self.params.terminal_growth_rate) / (
                self.params.wacc - self.params.terminal_growth_rate)
            tv = min(tv, final_fcf * self.params.terminal_multiple_cap)
        else:
            tv = 0

        # PV
        pv_fcf = sum(fcf / (1 + self.params.wacc) ** (i + 0.5) for i, fcf in enumerate(fcfs))
        pv_tv = tv / (1 + self.params.wacc) ** len(fcfs)

        ev = max(0, pv_fcf + pv_tv)

        # Equity bridge
        final_cash = financials[-1]['cash']
        final_debt = financials[-1]['debt']
        final_recl = financials[-1]['reclamation']

        unfunded_recl = max(0, final_recl - self.params.restricted_cash * 0.95)
        equity = max(0, ev + final_cash - final_debt - unfunded_recl)

        per_share = equity / self.params.shares_outstanding_mm

        avg_ebitda = np.mean([f['total_ebitda'] for f in financials])
        avg_fcf = np.mean(fcfs)
        avg_cent_share = np.mean([f['centurion_share'] for f in financials])

        return {
            'enterprise_value': ev,
            'equity_value': equity,
            'equity_value_per_share': per_share,
            'pv_fcf': pv_fcf,
            'pv_terminal': pv_tv,
            'avg_ebitda': avg_ebitda,
            'avg_fcf': avg_fcf,
            'avg_centurion_ebitda_share': avg_cent_share,
            'final_cash': final_cash,
            'final_debt': final_debt,
        }

    def run_simulation(self) -> pd.DataFrame:
        """Run Monte Carlo simulation."""
        print(f"Running BTU Monte Carlo simulation (Calibrated)...")
        print(f"Simulations: {self.params.n_simulations}")

        thermal_prices, met_prices = self._simulate_coal_prices()

        results = []
        for sim in range(self.params.n_simulations):
            if (sim + 1) % 2000 == 0:
                print(f"  {sim + 1}/{self.params.n_simulations}...")

            financials = []
            cash, debt, recl = None, None, None

            for yr in range(self.params.n_years):
                seg = self._calc_segment_financials(yr, thermal_prices[sim, yr], met_prices[sim, yr])
                full = self._calc_full_financials(yr, seg, cash, debt, recl)
                financials.append(full)
                cash, debt, recl = full['cash'], full['debt'], full['reclamation']

            val = self._calc_valuation(financials)

            results.append({
                'simulation': sim + 1,
                'avg_thermal_price': np.mean(thermal_prices[sim]),
                'avg_met_price': np.mean(met_prices[sim]),
                **val
            })

        self.simulation_results = pd.DataFrame(results)
        print("Simulation complete!")
        return self.simulation_results

    def analyze_results(self) -> Dict:
        """Analyze results."""
        df = self.simulation_results
        pcts = [5, 25, 50, 75, 95]

        return {
            'n_simulations': len(df),
            'equity_value_per_share': {
                'mean': df['equity_value_per_share'].mean(),
                'median': df['equity_value_per_share'].median(),
                'std': df['equity_value_per_share'].std(),
                'min': df['equity_value_per_share'].min(),
                'max': df['equity_value_per_share'].max(),
                **{f'p{p:02d}': df['equity_value_per_share'].quantile(p/100) for p in pcts}
            },
            'enterprise_value': {
                'mean': df['enterprise_value'].mean(),
                'median': df['enterprise_value'].median(),
                'std': df['enterprise_value'].std(),
            },
            'avg_ebitda': {
                'mean': df['avg_ebitda'].mean(),
                'median': df['avg_ebitda'].median(),
                'std': df['avg_ebitda'].std(),
            },
            'avg_fcf': {
                'mean': df['avg_fcf'].mean(),
                'median': df['avg_fcf'].median(),
                'std': df['avg_fcf'].std(),
            },
            'centurion_ebitda_contribution': {
                'mean': df['avg_centurion_ebitda_share'].mean(),
                'median': df['avg_centurion_ebitda_share'].median(),
            },
            'correlations': {
                'thermal_price_vs_equity_value': df['avg_thermal_price'].corr(df['equity_value_per_share']),
                'met_price_vs_equity_value': df['avg_met_price'].corr(df['equity_value_per_share']),
            },
            'percentile_simulations': {
                f'p{p:02d}': int(df.loc[(df['equity_value_per_share'] - df['equity_value_per_share'].quantile(p/100)).abs().idxmin(), 'simulation'])
                for p in pcts
            }
        }

    def generate_visualizations(self, output_dir: Path):
        """Generate charts."""
        df = self.simulation_results
        sns.set_style("whitegrid")

        # 1. Equity distribution
        fig, ax = plt.subplots(figsize=(12, 7))
        ax.hist(df['equity_value_per_share'], bins=50, edgecolor='black', alpha=0.7, color='steelblue')
        median = df['equity_value_per_share'].median()
        p05 = df['equity_value_per_share'].quantile(0.05)
        p95 = df['equity_value_per_share'].quantile(0.95)
        ax.axvline(median, color='red', linestyle='--', linewidth=2, label=f'Median: ${median:.2f}')
        ax.axvline(p05, color='orange', linestyle=':', linewidth=2, label=f'P05: ${p05:.2f}')
        ax.axvline(p95, color='green', linestyle=':', linewidth=2, label=f'P95: ${p95:.2f}')
        ax.axvline(24, color='purple', linestyle='-', linewidth=2, label='Market: $24')
        ax.set_xlabel('Equity Value per Share ($)')
        ax.set_ylabel('Frequency')
        ax.set_title('BTU: Equity Value Distribution (10,000 Simulations)')
        ax.legend()
        plt.tight_layout()
        plt.savefig(output_dir / 'equity_value_distribution.png', dpi=300)
        plt.close()

        # 2-5. Other charts
        for name, col, color in [
            ('met_price_sensitivity', 'avg_met_price', 'darkblue'),
            ('thermal_price_sensitivity', 'avg_thermal_price', 'darkorange')
        ]:
            fig, ax = plt.subplots(figsize=(12, 7))
            ax.scatter(df[col], df['equity_value_per_share'], alpha=0.3, s=10, c=color)
            corr = df[col].corr(df['equity_value_per_share'])
            ax.set_xlabel(f'Average {"Met" if "met" in col else "Thermal"} Coal Price ($/t)')
            ax.set_ylabel('Equity Value per Share ($)')
            ax.set_title(f'Price Sensitivity (Correlation: {corr:.3f})')
            z = np.polyfit(df[col], df['equity_value_per_share'], 1)
            ax.plot(df[col].sort_values(), np.poly1d(z)(df[col].sort_values()), 'r--', linewidth=2)
            plt.tight_layout()
            plt.savefig(output_dir / f'{name}.png', dpi=300)
            plt.close()

        # Price matrix
        fig, ax = plt.subplots(figsize=(12, 8))
        sc = ax.scatter(df['avg_met_price'], df['avg_thermal_price'],
                       c=df['equity_value_per_share'], cmap='RdYlGn', alpha=0.5, s=20)
        plt.colorbar(sc, ax=ax, label='Equity Value ($)')
        ax.set_xlabel('Met Coal Price ($/t)')
        ax.set_ylabel('Thermal Coal Price ($/t)')
        ax.set_title('Coal Prices vs Equity Value')
        plt.tight_layout()
        plt.savefig(output_dir / 'coal_price_matrix.png', dpi=300)
        plt.close()

        # Centurion
        fig, ax = plt.subplots(figsize=(12, 7))
        cent_pct = df['avg_centurion_ebitda_share'] * 100
        ax.hist(cent_pct, bins=40, edgecolor='black', alpha=0.7, color='darkgreen')
        ax.axvline(cent_pct.median(), color='red', linestyle='--', linewidth=2,
                   label=f'Median: {cent_pct.median():.1f}%')
        ax.set_xlabel('Centurion Share of Segment EBITDA (%)')
        ax.set_ylabel('Frequency')
        ax.set_title('Centurion Mine Contribution')
        ax.legend()
        plt.tight_layout()
        plt.savefig(output_dir / 'centurion_contribution.png', dpi=300)
        plt.close()

        print(f"Generated charts in {output_dir}")

    def export_results(self, output_dir: Path):
        """Export results."""
        output_dir.mkdir(parents=True, exist_ok=True)
        self.simulation_results.to_csv(output_dir / 'valuation_distribution.csv', index=False)

        summary = self.analyze_results()
        with open(output_dir / 'summary_statistics.json', 'w') as f:
            json.dump(summary, f, indent=2)

        for p in [5, 25, 50, 75, 95]:
            sim_id = summary['percentile_simulations'][f'p{p:02d}']
            self.simulation_results[self.simulation_results['simulation'] == sim_id].to_csv(
                output_dir / f'scenario_p{p:02d}.csv', index=False)

        print(f"Exported to {output_dir}")


def main():
    params = BTUModelParameters()
    model = PeabodyEnergyModel(params)

    print("=" * 70)
    print("PEABODY ENERGY (BTU) MONTE CARLO MODEL - CALIBRATED")
    print("=" * 70)
    print(f"\nCalibrated to FY2025: Revenue ~$3.9B, EBITDA ~$304M")
    print(f"Coal Prices: Thermal ${params.thermal_start_price}/t, Met ${params.met_start_price}/t")
    print(f"WACC: {params.wacc:.1%}, Terminal growth: {params.terminal_growth_rate:.1%}")
    print("=" * 70 + "\n")

    model.run_simulation()

    print("\n" + "=" * 70)
    print("RESULTS")
    print("=" * 70)

    summary = model.analyze_results()
    ev = summary['equity_value_per_share']

    print(f"\nEquity Value per Share:")
    print(f"  Mean: ${ev['mean']:.2f}")
    print(f"  Median: ${ev['median']:.2f}")
    print(f"  P05-P95: ${ev['p05']:.2f} - ${ev['p95']:.2f}")

    print(f"\nAvg EBITDA: ${summary['avg_ebitda']['median']:.0f}M")
    print(f"Avg FCF: ${summary['avg_fcf']['median']:.0f}M")

    print(f"\nCorrelations:")
    print(f"  Met coal: {summary['correlations']['met_price_vs_equity_value']:.3f}")
    print(f"  Thermal: {summary['correlations']['thermal_price_vs_equity_value']:.3f}")

    print(f"\n" + "=" * 70)
    print("MARKET COMPARISON")
    print("=" * 70)
    print(f"Model median: ${ev['median']:.2f}")
    print(f"Market price: ~$24")
    diff = (ev['median'] / 24 - 1) * 100
    print(f"Difference: {diff:+.1f}%")

    output_dir = Path(__file__).parent.parent.parent / 'output' / 'btu'
    model.export_results(output_dir)
    model.generate_visualizations(output_dir)

    print("\n" + "=" * 70)
    print("Complete!")
    print("=" * 70)


if __name__ == "__main__":
    main()
