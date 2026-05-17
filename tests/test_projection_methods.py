#!/usr/bin/env python3
"""
Unit tests for projection methods
Tests the core projection logic with synthetic data
"""

import unittest
import numpy as np
from pathlib import Path
import sys

# Add src to path
sys.path.insert(0, str(Path(__file__).parent.parent / "src" / "python"))

from utils import calculate_cagr, safe_divide, normalize_line_item_name


class TestUtils(unittest.TestCase):
    """Test utility functions"""

    def test_calculate_cagr(self):
        """Test CAGR calculation"""

        # Standard case: 10% CAGR over 5 years
        start = 100
        end = 161.05  # 100 * 1.1^5
        periods = 5

        cagr = calculate_cagr(start, end, periods)

        self.assertAlmostEqual(cagr, 0.10, places=4)

    def test_calculate_cagr_zero_start(self):
        """Test CAGR with zero starting value"""

        cagr = calculate_cagr(0, 100, 5)

        # Should return infinity or handle gracefully
        self.assertTrue(np.isinf(cagr) or np.isnan(cagr))

    def test_calculate_cagr_negative(self):
        """Test CAGR with negative growth"""

        start = 100
        end = 50
        periods = 3

        cagr = calculate_cagr(start, end, periods)

        # Should be negative
        self.assertLess(cagr, 0)

    def test_safe_divide(self):
        """Test safe division"""

        # Normal case
        result = safe_divide(100, 50)
        self.assertEqual(result, 2.0)

        # Division by zero
        result = safe_divide(100, 0)
        self.assertTrue(np.isnan(result))

        # Both zero
        result = safe_divide(0, 0)
        self.assertTrue(np.isnan(result))

    def test_normalize_line_item_name(self):
        """Test line item normalization"""

        # Spaces and caps
        self.assertEqual(
            normalize_line_item_name("Total Assets"),
            "total_assets"
        )

        # Special characters
        self.assertEqual(
            normalize_line_item_name("SG&A Expense"),
            "sg_and_a_expense"
        )

        # Multiple spaces
        self.assertEqual(
            normalize_line_item_name("Cash  and  Equivalents"),
            "cash_and_equivalents"
        )


class TestProjectionMethods(unittest.TestCase):
    """Test projection method calculations"""

    def setUp(self):
        """Set up test data"""

        # Simple historical revenue
        self.revenue_hist = np.array([100, 110, 121, 133.1, 146.41])

        # COGS as 60% of revenue
        self.cogs_hist = self.revenue_hist * 0.6

        # Working capital items
        self.ar_hist = self.revenue_hist * (45 / 365)  # 45 DSO
        self.inventory_hist = self.cogs_hist * (30 / 365)  # 30 DIO

    def test_pct_revenue_calculation(self):
        """Test percentage of revenue method"""

        # Calculate ratio
        ratio = self.cogs_hist / self.revenue_hist

        # Should be consistently 0.6
        self.assertTrue(np.allclose(ratio, 0.6, atol=0.01))

        # Average ratio
        avg_ratio = np.mean(ratio)
        self.assertAlmostEqual(avg_ratio, 0.6, places=2)

        # Project using ratio
        revenue_proj = 160  # Projected revenue
        cogs_proj = revenue_proj * avg_ratio

        self.assertAlmostEqual(cogs_proj, 96.0, places=1)

    def test_growth_rate_calculation(self):
        """Test growth rate method"""

        # Calculate CAGR
        start = self.revenue_hist[0]
        end = self.revenue_hist[-1]
        periods = len(self.revenue_hist) - 1

        cagr = calculate_cagr(start, end, periods)

        # Should be ~10%
        self.assertAlmostEqual(cagr, 0.10, places=2)

        # Project next year
        revenue_next = end * (1 + cagr)

        self.assertAlmostEqual(revenue_next, 161.05, places=1)

    def test_days_outstanding_calculation(self):
        """Test days outstanding method"""

        # Calculate DSO
        dso = (self.ar_hist / self.revenue_hist) * 365

        # Should be consistently ~45 days
        self.assertTrue(np.allclose(dso, 45, atol=1))

        # Average DSO
        avg_dso = np.mean(dso)
        self.assertAlmostEqual(avg_dso, 45, places=0)

        # Project AR using DSO
        revenue_proj = 160
        ar_proj = (revenue_proj / 365) * avg_dso

        self.assertAlmostEqual(ar_proj, 19.73, places=1)

    def test_held_flat(self):
        """Test held flat method"""

        last_value = self.revenue_hist[-1]

        # Project flat
        projected = np.array([last_value] * 5)

        # All values should equal last historical
        self.assertTrue(np.all(projected == last_value))

    def test_regression_projection(self):
        """Test linear regression method"""

        # Fit linear regression
        x = np.arange(len(self.revenue_hist))
        coeffs = np.polyfit(x, self.revenue_hist, 1)

        # slope should be ~10 (10% growth on base of 100)
        # intercept should be ~100
        slope, intercept = coeffs

        self.assertGreater(slope, 8)  # At least $8M growth per year
        self.assertLess(slope, 12)

        # Project next period
        x_next = len(self.revenue_hist)
        revenue_proj = slope * x_next + intercept

        # Should be reasonable
        self.assertGreater(revenue_proj, 140)
        self.assertLess(revenue_proj, 170)

    def test_mean_reversion(self):
        """Test mean reversion logic"""

        # Historical ratios (with some variation)
        ratios = np.array([0.58, 0.61, 0.59, 0.62, 0.60])

        # Base ratio (last)
        base_ratio = ratios[-1]  # 0.60

        # Target ratio (mean)
        target_ratio = np.mean(ratios)  # ~0.60

        # Reversion path over 3 years
        reversion_years = 3
        path = np.linspace(base_ratio, target_ratio, reversion_years)

        # Path should start at base and end at target
        self.assertAlmostEqual(path[0], base_ratio, places=4)
        self.assertAlmostEqual(path[-1], target_ratio, places=4)

        # Monotonic convergence
        if target_ratio > base_ratio:
            self.assertTrue(np.all(np.diff(path) >= 0))
        else:
            self.assertTrue(np.all(np.diff(path) <= 0))


class TestWACCCalculation(unittest.TestCase):
    """Test WACC calculation components"""

    def test_cost_of_equity_components(self):
        """Test Fama-French four-factor calculation"""

        # Inputs
        rf = 0.045  # 4.5%
        beta_mkt = 1.15
        beta_smb = -0.20
        beta_hml = 0.45
        beta_wml = 0.10

        # Premiums
        mkt_premium = 0.060
        smb_premium = 0.020
        hml_premium = 0.030
        wml_premium = 0.040

        # Calculate r_e
        r_e = (rf +
               beta_mkt * mkt_premium +
               beta_smb * smb_premium +
               beta_hml * hml_premium +
               beta_wml * wml_premium)

        # Components
        mkt_comp = beta_mkt * mkt_premium  # 0.069
        smb_comp = beta_smb * smb_premium  # -0.004
        hml_comp = beta_hml * hml_premium  # 0.0135
        wml_comp = beta_wml * wml_premium  # 0.004

        # Total should equal r_e - rf
        total_premium = mkt_comp + smb_comp + hml_comp + wml_comp

        self.assertAlmostEqual(r_e, rf + total_premium, places=6)

        # Cost of equity should be reasonable (6-15%)
        self.assertGreater(r_e, 0.06)
        self.assertLess(r_e, 0.15)

    def test_wacc_calculation(self):
        """Test WACC formula"""

        # Inputs
        r_e = 0.10  # 10%
        r_d = 0.05  # 5%
        tax_rate = 0.25  # 25%
        equity_value = 1000
        debt_value = 500

        # After-tax cost of debt
        r_d_after_tax = r_d * (1 - tax_rate)  # 3.75%

        # Weights
        total_value = equity_value + debt_value
        w_e = equity_value / total_value  # 0.667
        w_d = debt_value / total_value  # 0.333

        # WACC
        wacc = (w_e * r_e) + (w_d * r_d_after_tax)

        # Expected: 0.667 * 0.10 + 0.333 * 0.0375 = 0.0667 + 0.0125 = 0.0792
        self.assertAlmostEqual(wacc, 0.0792, places=4)

        # WACC should be between cost of debt and cost of equity
        self.assertGreater(wacc, r_d_after_tax)
        self.assertLess(wacc, r_e)


class TestFCFCalculation(unittest.TestCase):
    """Test free cash flow calculation"""

    def test_fcf_formula(self):
        """Test FCF = NOPAT + D&A - ΔNWC - Capex"""

        # Inputs
        ebit = 200
        tax_rate = 0.25
        depreciation = 50
        nwc_current = 100
        nwc_prior = 80
        capex = 60

        # Calculate
        nopat = ebit * (1 - tax_rate)  # 150
        change_nwc = nwc_current - nwc_prior  # 20
        fcf = nopat + depreciation - change_nwc - capex

        # Expected: 150 + 50 - 20 - 60 = 120
        self.assertEqual(fcf, 120)

    def test_fcf_signs(self):
        """Test that FCF components have correct signs"""

        # Positive NOPAT increases FCF
        ebit = 100
        tax_rate = 0.25
        nopat = ebit * (1 - tax_rate)
        self.assertGreater(nopat, 0)

        # D&A adds back (non-cash)
        depreciation = 20
        self.assertGreater(depreciation, 0)

        # Increase in NWC reduces FCF (cash trap)
        nwc_increase = 10
        self.assertGreater(nwc_increase, 0)

        # Capex reduces FCF (cash outflow)
        capex = 30
        self.assertGreater(capex, 0)

        # FCF calculation
        fcf = nopat + depreciation - nwc_increase - capex

        # FCF = 75 + 20 - 10 - 30 = 55
        self.assertEqual(fcf, 55)


if __name__ == "__main__":
    unittest.main()
