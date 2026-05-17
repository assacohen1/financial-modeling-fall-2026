#!/usr/bin/env python3
"""
Output Comparison Tool for Regression Testing
Compares financial model outputs against expected reference outputs
"""

import argparse
import json
import sys
from pathlib import Path
from typing import Dict, List, Tuple, Any

import pandas as pd
import numpy as np


class OutputComparator:
    """Compare model outputs against expected results"""

    def __init__(self,
                 tolerance_pct: float = 0.001,
                 tolerance_abs: float = 1_000_000,
                 verbose: bool = False):
        """
        Initialize comparator

        Args:
            tolerance_pct: Percentage tolerance (0.001 = 0.1%)
            tolerance_abs: Absolute tolerance in dollars
            verbose: Print detailed differences
        """
        self.tolerance_pct = tolerance_pct
        self.tolerance_abs = tolerance_abs
        self.verbose = verbose

        self.differences = []
        self.warnings = []
        self.errors = []

    def compare_directories(self,
                            expected_dir: Path,
                            actual_dir: Path) -> bool:
        """
        Compare all outputs in two directories

        Args:
            expected_dir: Directory with expected outputs
            actual_dir: Directory with actual outputs

        Returns:
            True if all comparisons pass, False otherwise
        """
        print(f"Comparing outputs:")
        print(f"  Expected: {expected_dir}")
        print(f"  Actual:   {actual_dir}")
        print()

        # Check both directories exist
        if not expected_dir.exists():
            self.errors.append(f"Expected directory not found: {expected_dir}")
            return False

        if not actual_dir.exists():
            self.errors.append(f"Actual directory not found: {actual_dir}")
            return False

        # Define files to compare with methods
        comparisons = [
            ("statements_historical.csv", self.compare_statements_csv),
            ("projected_statements.csv", self.compare_statements_csv),
            ("integrity_log.csv", self.compare_integrity_csv),
            ("assumption_sheet.csv", self.compare_assumptions_csv),
            ("wacc_calculation.json", self.compare_wacc_json),
            ("valuation.json", self.compare_valuation_json),
            ("sensitivity_heatmap.csv", self.compare_sensitivity_csv),
            ("tornado.csv", self.compare_tornado_csv),
            ("scenarios.csv", self.compare_scenarios_csv),
        ]

        # Run comparisons
        all_passed = True

        for filename, compare_func in comparisons:
            expected_file = expected_dir / filename
            actual_file = actual_dir / filename

            # Skip if expected file doesn't exist (optional output)
            if not expected_file.exists():
                self.warnings.append(f"Skipping {filename} (not in expected outputs)")
                continue

            # Error if actual file missing but expected exists
            if not actual_file.exists():
                self.errors.append(f"Missing output: {filename}")
                all_passed = False
                continue

            # Run comparison
            print(f"Comparing {filename}...", end=" ")

            try:
                passed = compare_func(expected_file, actual_file)

                if passed:
                    print("✓ PASS")
                else:
                    print("✗ FAIL")
                    all_passed = False

            except Exception as e:
                print(f"✗ ERROR: {e}")
                self.errors.append(f"Error comparing {filename}: {e}")
                all_passed = False

        return all_passed

    def compare_statements_csv(self,
                                 expected_file: Path,
                                 actual_file: Path) -> bool:
        """Compare financial statements CSV files"""

        expected = pd.read_csv(expected_file)
        actual = pd.read_csv(actual_file)

        # Check row counts match
        if len(expected) != len(actual):
            self.differences.append(
                f"{expected_file.name}: Row count mismatch "
                f"(expected {len(expected)}, got {len(actual)})"
            )
            return False

        # Merge on key columns
        key_cols = ['period', 'statement', 'line_item']
        merged = expected.merge(
            actual,
            on=key_cols,
            suffixes=('_expected', '_actual'),
            how='outer',
            indicator=True
        )

        # Check for missing rows
        missing_expected = merged[merged['_merge'] == 'right_only']
        missing_actual = merged[merged['_merge'] == 'left_only']

        if len(missing_expected) > 0:
            self.differences.append(
                f"{expected_file.name}: {len(missing_expected)} rows in actual but not expected"
            )

        if len(missing_actual) > 0:
            self.differences.append(
                f"{expected_file.name}: {len(missing_actual)} rows in expected but not actual"
            )

        # Compare values for matching rows
        matched = merged[merged['_merge'] == 'both']
        value_diffs = []

        for idx, row in matched.iterrows():
            expected_val = row['value_expected']
            actual_val = row['value_actual']

            if pd.isna(expected_val) and pd.isna(actual_val):
                continue  # Both NA is fine

            if pd.isna(expected_val) or pd.isna(actual_val):
                value_diffs.append(
                    f"{row['period']}/{row['statement']}/{row['line_item']}: "
                    f"NA mismatch (expected={expected_val}, actual={actual_val})"
                )
                continue

            # Calculate tolerance
            abs_diff = abs(expected_val - actual_val)
            rel_diff = abs_diff / max(abs(expected_val), abs(actual_val), 1.0)

            if abs_diff > self.tolerance_abs and rel_diff > self.tolerance_pct:
                value_diffs.append(
                    f"{row['period']}/{row['statement']}/{row['line_item']}: "
                    f"expected={expected_val:.2f}, actual={actual_val:.2f}, "
                    f"diff={abs_diff:.2f} ({rel_diff*100:.2f}%)"
                )

        if value_diffs:
            self.differences.append(
                f"{expected_file.name}: {len(value_diffs)} value mismatches"
            )

            if self.verbose:
                for diff in value_diffs[:10]:  # Show first 10
                    self.differences.append(f"  {diff}")

            return False

        return True

    def compare_integrity_csv(self,
                               expected_file: Path,
                               actual_file: Path) -> bool:
        """Compare integrity check logs"""

        expected = pd.read_csv(expected_file)
        actual = pd.read_csv(actual_file)

        # Key columns
        key_cols = ['period', 'check']

        # Merge
        merged = expected.merge(
            actual,
            on=key_cols,
            suffixes=('_expected', '_actual'),
            how='outer',
            indicator=True
        )

        # Check for missing checks
        if (merged['_merge'] != 'both').any():
            missing = len(merged[merged['_merge'] != 'both'])
            self.differences.append(
                f"{expected_file.name}: {missing} check mismatches"
            )
            return False

        # Compare pass/fail status (must match exactly)
        matched = merged[merged['_merge'] == 'both']
        status_diffs = matched[matched['passed_expected'] != matched['passed_actual']]

        if len(status_diffs) > 0:
            self.differences.append(
                f"{expected_file.name}: {len(status_diffs)} status mismatches"
            )

            if self.verbose:
                for idx, row in status_diffs.head(10).iterrows():
                    self.differences.append(
                        f"  {row['period']}/{row['check']}: "
                        f"expected={row['passed_expected']}, actual={row['passed_actual']}"
                    )

            return False

        return True

    def compare_assumptions_csv(self,
                                 expected_file: Path,
                                 actual_file: Path) -> bool:
        """Compare assumption sheets"""

        expected = pd.read_csv(expected_file)
        actual = pd.read_csv(actual_file)

        # Compare methods (should match exactly)
        key_cols = ['line_item', 'statement']

        merged = expected.merge(
            actual,
            on=key_cols,
            suffixes=('_expected', '_actual'),
            how='outer',
            indicator=True
        )

        # Check for missing items
        if (merged['_merge'] != 'both').any():
            missing = len(merged[merged['_merge'] != 'both'])
            self.differences.append(
                f"{expected_file.name}: {missing} line item mismatches"
            )
            return False

        # Compare methods
        matched = merged[merged['_merge'] == 'both']
        method_diffs = matched[matched['method_expected'] != matched['method_actual']]

        if len(method_diffs) > 0:
            self.warnings.append(
                f"{expected_file.name}: {len(method_diffs)} method changes"
            )

            if self.verbose:
                for idx, row in method_diffs.head(5).iterrows():
                    self.warnings.append(
                        f"  {row['line_item']}: "
                        f"{row['method_expected']} → {row['method_actual']}"
                    )

        # Method changes are warnings, not failures
        return True

    def compare_wacc_json(self,
                           expected_file: Path,
                           actual_file: Path) -> bool:
        """Compare WACC calculations"""

        with open(expected_file) as f:
            expected = json.load(f)

        with open(actual_file) as f:
            actual = json.load(f)

        # Compare WACC value (key metric)
        expected_wacc = expected['wacc']
        actual_wacc = actual['wacc']

        diff = abs(expected_wacc - actual_wacc)

        if diff > 0.001:  # 0.1 percentage points
            self.differences.append(
                f"{expected_file.name}: WACC mismatch "
                f"(expected={expected_wacc:.4f}, actual={actual_wacc:.4f}, "
                f"diff={diff:.4f})"
            )
            return False

        # Compare components (informational)
        components = ['cost_of_equity', 'cost_of_debt', 'weights']

        for comp in components:
            if comp not in expected or comp not in actual:
                continue

            expected_val = expected[comp]
            actual_val = actual[comp]

            if isinstance(expected_val, dict):
                # Compare nested dict
                for key in expected_val:
                    if key not in actual_val:
                        continue

                    exp = expected_val[key]
                    act = actual_val[key]

                    if isinstance(exp, (int, float)) and isinstance(act, (int, float)):
                        if abs(exp - act) > 0.005:  # 0.5 percentage points
                            self.warnings.append(
                                f"{expected_file.name}: {comp}.{key} differs "
                                f"(expected={exp:.4f}, actual={act:.4f})"
                            )

        return True

    def compare_valuation_json(self,
                                expected_file: Path,
                                actual_file: Path) -> bool:
        """Compare DCF valuation results"""

        with open(expected_file) as f:
            expected = json.load(f)

        with open(actual_file) as f:
            actual = json.load(f)

        # Compare equity value per share (key output)
        expected_value = expected['per_share']['value_per_share']
        actual_value = actual['per_share']['value_per_share']

        abs_diff = abs(expected_value - actual_value)
        rel_diff = abs_diff / max(abs(expected_value), abs(actual_value), 1.0)

        # Tolerance: 1% or $0.50
        if abs_diff > 0.50 and rel_diff > 0.01:
            self.differences.append(
                f"{expected_file.name}: Equity value per share mismatch "
                f"(expected=${expected_value:.2f}, actual=${actual_value:.2f}, "
                f"diff=${abs_diff:.2f})"
            )
            return False

        # Compare enterprise value
        expected_ev = expected['dcf']['enterprise_value']
        actual_ev = actual['dcf']['enterprise_value']

        ev_diff_pct = abs(expected_ev - actual_ev) / max(abs(expected_ev), abs(actual_ev), 1.0)

        if ev_diff_pct > 0.02:  # 2%
            self.warnings.append(
                f"{expected_file.name}: Enterprise value differs by {ev_diff_pct*100:.1f}%"
            )

        return True

    def compare_sensitivity_csv(self,
                                 expected_file: Path,
                                 actual_file: Path) -> bool:
        """Compare sensitivity heatmap"""

        expected = pd.read_csv(expected_file)
        actual = pd.read_csv(actual_file)

        # Compare dimensions
        if len(expected) != len(actual):
            self.differences.append(
                f"{expected_file.name}: Grid size mismatch "
                f"(expected {len(expected)} points, got {len(actual)})"
            )
            return False

        # Merge on WACC and growth
        merged = expected.merge(
            actual,
            on=['wacc', 'terminal_growth'],
            suffixes=('_expected', '_actual'),
            how='outer',
            indicator=True
        )

        # Check for missing points
        if (merged['_merge'] != 'both').any():
            missing = len(merged[merged['_merge'] != 'both'])
            self.differences.append(
                f"{expected_file.name}: {missing} grid point mismatches"
            )
            return False

        # Compare values (allow 2% tolerance for sensitivity)
        matched = merged[merged['_merge'] == 'both']
        value_diffs = []

        for idx, row in matched.iterrows():
            expected_val = row['value_per_share_expected']
            actual_val = row['value_per_share_actual']

            rel_diff = abs(expected_val - actual_val) / max(abs(expected_val), abs(actual_val), 1.0)

            if rel_diff > 0.02:  # 2%
                value_diffs.append(
                    f"WACC={row['wacc']:.3f}, g={row['terminal_growth']:.3f}: "
                    f"diff={rel_diff*100:.1f}%"
                )

        if value_diffs:
            self.warnings.append(
                f"{expected_file.name}: {len(value_diffs)} sensitivity point differences (>2%)"
            )

        # Sensitivity differences are warnings, not failures
        return True

    def compare_tornado_csv(self,
                             expected_file: Path,
                             actual_file: Path) -> bool:
        """Compare tornado diagram data"""

        expected = pd.read_csv(expected_file)
        actual = pd.read_csv(actual_file)

        # Compare driver list
        expected_drivers = set(expected['driver'])
        actual_drivers = set(actual['driver'])

        if expected_drivers != actual_drivers:
            missing = expected_drivers - actual_drivers
            extra = actual_drivers - expected_drivers

            if missing:
                self.warnings.append(
                    f"{expected_file.name}: Missing drivers: {missing}"
                )

            if extra:
                self.warnings.append(
                    f"{expected_file.name}: Extra drivers: {extra}"
                )

        # Tornado differences are informational
        return True

    def compare_scenarios_csv(self,
                               expected_file: Path,
                               actual_file: Path) -> bool:
        """Compare scenario analysis"""

        expected = pd.read_csv(expected_file)
        actual = pd.read_csv(actual_file)

        # Merge on scenario name
        merged = expected.merge(
            actual,
            on='scenario',
            suffixes=('_expected', '_actual'),
            how='outer',
            indicator=True
        )

        # Check for missing scenarios
        if (merged['_merge'] != 'both').any():
            missing = len(merged[merged['_merge'] != 'both'])
            self.differences.append(
                f"{expected_file.name}: {missing} scenario mismatches"
            )
            return False

        # Compare values (allow 2% tolerance)
        matched = merged[merged['_merge'] == 'both']
        value_diffs = []

        for idx, row in matched.iterrows():
            expected_val = row['equity_value_per_share_expected']
            actual_val = row['equity_value_per_share_actual']

            rel_diff = abs(expected_val - actual_val) / max(abs(expected_val), abs(actual_val), 1.0)

            if rel_diff > 0.02:  # 2%
                value_diffs.append(
                    f"{row['scenario']}: diff={rel_diff*100:.1f}%"
                )

        if value_diffs:
            self.warnings.append(
                f"{expected_file.name}: {len(value_diffs)} scenario differences (>2%)"
            )

        # Scenario differences are warnings
        return True

    def generate_report(self, output_file: Path = None) -> str:
        """Generate comparison report"""

        lines = []
        lines.append("=" * 60)
        lines.append("OUTPUT COMPARISON REPORT")
        lines.append("=" * 60)
        lines.append("")

        # Summary
        if not self.errors and not self.differences:
            lines.append("✓ ALL COMPARISONS PASSED")
        else:
            lines.append("✗ COMPARISON FAILED")

        lines.append("")
        lines.append(f"Errors: {len(self.errors)}")
        lines.append(f"Differences: {len(self.differences)}")
        lines.append(f"Warnings: {len(self.warnings)}")
        lines.append("")

        # Errors
        if self.errors:
            lines.append("ERRORS:")
            lines.append("-" * 60)
            for error in self.errors:
                lines.append(f"  ✗ {error}")
            lines.append("")

        # Differences
        if self.differences:
            lines.append("DIFFERENCES:")
            lines.append("-" * 60)
            for diff in self.differences:
                lines.append(f"  • {diff}")
            lines.append("")

        # Warnings
        if self.warnings:
            lines.append("WARNINGS:")
            lines.append("-" * 60)
            for warning in self.warnings:
                lines.append(f"  ! {warning}")
            lines.append("")

        lines.append("=" * 60)

        report = "\n".join(lines)

        # Write to file if specified
        if output_file:
            output_file.write_text(report)

        return report


def main():
    parser = argparse.ArgumentParser(
        description="Compare financial model outputs for regression testing"
    )

    parser.add_argument(
        "--expected",
        type=Path,
        required=True,
        help="Directory with expected outputs"
    )

    parser.add_argument(
        "--actual",
        type=Path,
        required=True,
        help="Directory with actual outputs to compare"
    )

    parser.add_argument(
        "--tolerance-pct",
        type=float,
        default=0.001,
        help="Percentage tolerance (default: 0.001 = 0.1%%)"
    )

    parser.add_argument(
        "--tolerance-abs",
        type=float,
        default=1_000_000,
        help="Absolute tolerance in dollars (default: $1M)"
    )

    parser.add_argument(
        "--output",
        type=Path,
        help="Output file for comparison report"
    )

    parser.add_argument(
        "--verbose",
        action="store_true",
        help="Print detailed differences"
    )

    args = parser.parse_args()

    # Run comparison
    comparator = OutputComparator(
        tolerance_pct=args.tolerance_pct,
        tolerance_abs=args.tolerance_abs,
        verbose=args.verbose
    )

    passed = comparator.compare_directories(args.expected, args.actual)

    # Generate report
    report = comparator.generate_report(args.output)

    print()
    print(report)

    # Exit code
    sys.exit(0 if passed else 1)


if __name__ == "__main__":
    main()
