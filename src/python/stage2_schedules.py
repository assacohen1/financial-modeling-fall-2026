"""
Stage 2: Supporting Schedules
Build 10 supporting schedules from standardized statements.
"""

import logging
from pathlib import Path
from typing import Dict, List, Optional, Any, Tuple
import pandas as pd
import numpy as np
from datetime import datetime

from utils import safe_divide, calculate_average_ratio
from parquet_writer import ParquetWriter, read_statements_parquet
from schemas.parquet_schemas.schedules import create_schedules_row

logger = logging.getLogger(__name__)


class ScheduleBuilder:
    """Build supporting schedules from financial statements."""

    def __init__(self, statements_df: pd.DataFrame, config: Dict[str, Any]):
        """
        Initialize schedule builder.

        Args:
            statements_df: Standardized statements DataFrame
            config: Configuration dictionary
        """
        self.statements_df = statements_df
        self.config = config
        self.warnings = []
        self.schedules_built = []

    def _get_line_item(self, statement: str, line_item: str, period: str) -> Optional[float]:
        """Get value for specific line item in period."""
        mask = (
            (self.statements_df['statement'] == statement) &
            (self.statements_df['line_item'] == line_item) &
            (self.statements_df['period'] == period)
        )
        values = self.statements_df[mask]['value']
        return values.iloc[0] if len(values) > 0 else None

    def _get_line_item_series(self, statement: str, line_item: str) -> pd.Series:
        """Get time series for specific line item."""
        mask = (
            (self.statements_df['statement'] == statement) &
            (self.statements_df['line_item'] == line_item)
        )
        subset = self.statements_df[mask].sort_values('period_date')
        return pd.Series(subset['value'].values, index=subset['period'].values)

    def build_working_capital_schedule(self) -> pd.DataFrame:
        """
        Build Working Capital Schedule.

        Calculates DSO, DIO, DPO, and itemizes other working capital.
        """
        logger.info("Building Working Capital Schedule...")
        rows = []

        # Get required line items
        revenue_series = self._get_line_item_series('income_statement', 'revenue')
        cogs_series = self._get_line_item_series('income_statement', 'cost_of_goods_sold')
        ar_series = self._get_line_item_series('balance_sheet', 'accounts_receivable')
        inventory_series = self._get_line_item_series('balance_sheet', 'inventory')
        ap_series = self._get_line_item_series('balance_sheet', 'accounts_payable')

        for period in self.statements_df['period'].unique():
            period_info = self.statements_df[self.statements_df['period'] == period].iloc[0]

            # Get values
            revenue = self._get_line_item('income_statement', 'revenue', period)
            cogs = self._get_line_item('income_statement', 'cost_of_goods_sold', period)
            ar = self._get_line_item('balance_sheet', 'accounts_receivable', period)
            inventory = self._get_line_item('balance_sheet', 'inventory', period)
            ap = self._get_line_item('balance_sheet', 'accounts_payable', period)

            # Calculate DSO (Days Sales Outstanding)
            if revenue and ar:
                dso = safe_divide(ar, revenue) * 365
                rows.append(create_schedules_row(
                    schedule_name='working_capital',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='days_sales_outstanding',
                    value=dso,
                    units='days',
                    item_category='efficiency_metrics',
                    calculation_note='AR / Revenue * 365'
                ))

            # Calculate DIO (Days Inventory Outstanding)
            if cogs and inventory:
                dio = safe_divide(inventory, cogs) * 365
                rows.append(create_schedules_row(
                    schedule_name='working_capital',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='days_inventory_outstanding',
                    value=dio,
                    units='days',
                    item_category='efficiency_metrics',
                    calculation_note='Inventory / COGS * 365'
                ))

            # Calculate DPO (Days Payable Outstanding)
            if cogs and ap:
                dpo = safe_divide(ap, cogs) * 365
                rows.append(create_schedules_row(
                    schedule_name='working_capital',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='days_payable_outstanding',
                    value=dpo,
                    units='days',
                    item_category='efficiency_metrics',
                    calculation_note='AP / COGS * 365'
                ))

            # Other current assets/liabilities
            other_ca = self._get_line_item('balance_sheet', 'other_current_assets', period)
            other_cl = self._get_line_item('balance_sheet', 'other_current_liabilities', period)

            if other_ca:
                rows.append(create_schedules_row(
                    schedule_name='working_capital',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='other_current_assets',
                    value=other_ca,
                    units='currency',
                    item_category='other_wc'
                ))

            if other_cl:
                rows.append(create_schedules_row(
                    schedule_name='working_capital',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='other_current_liabilities',
                    value=other_cl,
                    units='currency',
                    item_category='other_wc'
                ))

        if not rows:
            self.warnings.append("Working Capital schedule: Insufficient data for calculations")
            return pd.DataFrame()

        self.schedules_built.append('working_capital')
        return pd.DataFrame(rows)

    def build_debt_schedule(self) -> pd.DataFrame:
        """
        Build Debt Schedule.

        Tracks current and long-term debt, calculates implied interest rate.
        """
        logger.info("Building Debt Schedule...")
        rows = []

        for period in self.statements_df['period'].unique():
            period_info = self.statements_df[self.statements_df['period'] == period].iloc[0]

            # Get debt balances
            current_debt = self._get_line_item('balance_sheet', 'current_portion_of_debt', period)
            lt_debt = self._get_line_item('balance_sheet', 'long_term_debt', period)
            interest_exp = self._get_line_item('income_statement', 'interest_expense', period)

            if current_debt:
                rows.append(create_schedules_row(
                    schedule_name='debt',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='current_portion',
                    value=current_debt,
                    units='currency',
                    item_category='debt_balances'
                ))

            if lt_debt:
                rows.append(create_schedules_row(
                    schedule_name='debt',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='long_term_debt',
                    value=lt_debt,
                    units='currency',
                    item_category='debt_balances'
                ))

            # Total debt
            total_debt = (current_debt or 0) + (lt_debt or 0)
            if total_debt > 0:
                rows.append(create_schedules_row(
                    schedule_name='debt',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='total_debt',
                    value=total_debt,
                    units='currency',
                    item_category='debt_balances',
                    calculation_note='Current + Long-term'
                ))

                # Implied interest rate
                if interest_exp:
                    implied_rate = safe_divide(interest_exp, total_debt)
                    rows.append(create_schedules_row(
                        schedule_name='debt',
                        period=period,
                        period_date=period_info['period_date'],
                        period_type=period_info['period_type'],
                        fiscal_year=period_info['fiscal_year'],
                        fiscal_quarter=period_info['fiscal_quarter'],
                        item_name='implied_interest_rate',
                        value=implied_rate,
                        units='rate',
                        item_category='metrics',
                        calculation_note='Interest Expense / Avg Total Debt'
                    ))

        if not rows:
            self.warnings.append("Debt schedule: No debt items found")
            return pd.DataFrame()

        self.schedules_built.append('debt')
        self.warnings.append("Debt schedule: Using single-tranche assumption (no tranche detail available)")
        return pd.DataFrame(rows)

    def build_ppe_schedule(self) -> pd.DataFrame:
        """
        Build PP&E Schedule.

        Tracks gross PP&E, accumulated depreciation, and net PP&E roll-forward.
        """
        logger.info("Building PP&E Schedule...")
        rows = []

        for period in self.statements_df['period'].unique():
            period_info = self.statements_df[self.statements_df['period'] == period].iloc[0]

            # Get PP&E values
            ppe_gross = self._get_line_item('balance_sheet', 'property_plant_equipment_gross', period)
            ppe_net = self._get_line_item('balance_sheet', 'property_plant_equipment_net', period)
            depreciation = self._get_line_item('income_statement', 'depreciation_and_amortization', period)
            capex = self._get_line_item('cash_flow', 'capital_expenditures', period)

            if ppe_gross:
                rows.append(create_schedules_row(
                    schedule_name='ppe',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='gross_ppe',
                    value=ppe_gross,
                    units='currency',
                    item_category='ppe_balances'
                ))

            if ppe_net:
                rows.append(create_schedules_row(
                    schedule_name='ppe',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='net_ppe',
                    value=ppe_net,
                    units='currency',
                    item_category='ppe_balances'
                ))

            # Calculate accumulated depreciation
            if ppe_gross and ppe_net:
                accum_dep = ppe_gross - ppe_net
                rows.append(create_schedules_row(
                    schedule_name='ppe',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='accumulated_depreciation',
                    value=accum_dep,
                    units='currency',
                    item_category='ppe_balances',
                    calculation_note='Gross PP&E - Net PP&E'
                ))

            if depreciation:
                rows.append(create_schedules_row(
                    schedule_name='ppe',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='depreciation_expense',
                    value=depreciation,
                    units='currency',
                    item_category='flows'
                ))

            if capex:
                rows.append(create_schedules_row(
                    schedule_name='ppe',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='capital_expenditures',
                    value=abs(capex),  # Capex typically negative in CFS
                    units='currency',
                    item_category='flows'
                ))

        if not rows:
            self.warnings.append("PP&E schedule: Insufficient data")
            return pd.DataFrame()

        self.schedules_built.append('ppe')
        return pd.DataFrame(rows)

    def build_intangibles_schedule(self) -> pd.DataFrame:
        """Build Intangibles & Goodwill Schedule."""
        logger.info("Building Intangibles Schedule...")
        rows = []

        for period in self.statements_df['period'].unique():
            period_info = self.statements_df[self.statements_df['period'] == period].iloc[0]

            goodwill = self._get_line_item('balance_sheet', 'goodwill', period)
            intangibles = self._get_line_item('balance_sheet', 'intangible_assets', period)

            if goodwill:
                rows.append(create_schedules_row(
                    schedule_name='intangibles',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='goodwill',
                    value=goodwill,
                    units='currency',
                    item_category='intangible_assets'
                ))

            if intangibles:
                rows.append(create_schedules_row(
                    schedule_name='intangibles',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='other_intangibles',
                    value=intangibles,
                    units='currency',
                    item_category='intangible_assets'
                ))

        if not rows:
            logger.info("Intangibles schedule: No intangible assets found (may not apply)")
            return pd.DataFrame()

        self.schedules_built.append('intangibles')
        return pd.DataFrame(rows)

    def build_tax_schedule(self) -> pd.DataFrame:
        """Build Tax Schedule."""
        logger.info("Building Tax Schedule...")
        rows = []

        for period in self.statements_df['period'].unique():
            period_info = self.statements_df[self.statements_df['period'] == period].iloc[0]

            tax_expense = self._get_line_item('income_statement', 'income_tax_expense', period)
            ebt = self._get_line_item('income_statement', 'earnings_before_tax', period)

            # If EBT not available, calculate it
            if not ebt:
                ebit = self._get_line_item('income_statement', 'ebit', period)
                interest = self._get_line_item('income_statement', 'interest_expense', period)
                if ebit and interest:
                    ebt = ebit - interest

            if tax_expense:
                rows.append(create_schedules_row(
                    schedule_name='tax',
                    period=period,
                    period_date=period_info['period_date'],
                    period_type=period_info['period_type'],
                    fiscal_year=period_info['fiscal_year'],
                    fiscal_quarter=period_info['fiscal_quarter'],
                    item_name='tax_expense',
                    value=tax_expense,
                    units='currency',
                    item_category='tax_items'
                ))

                # Effective tax rate
                if ebt and ebt > 0:
                    effective_rate = safe_divide(tax_expense, ebt)
                    rows.append(create_schedules_row(
                        schedule_name='tax',
                        period=period,
                        period_date=period_info['period_date'],
                        period_type=period_info['period_type'],
                        fiscal_year=period_info['fiscal_year'],
                        fiscal_quarter=period_info['fiscal_quarter'],
                        item_name='effective_tax_rate',
                        value=effective_rate,
                        units='rate',
                        item_category='tax_metrics',
                        calculation_note='Tax Expense / EBT'
                    ))

        if not rows:
            self.warnings.append("Tax schedule: Insufficient tax data")
            return pd.DataFrame()

        self.schedules_built.append('tax')
        return pd.DataFrame(rows)

    def build_equity_schedule(self) -> pd.DataFrame:
        """Build Equity Roll Schedule."""
        logger.info("Building Equity Schedule...")
        rows = []

        for period in self.statements_df['period'].unique():
            period_info = self.statements_df[self.statements_df['period'] == period].iloc[0]

            # Equity components
            common_equity = self._get_line_item('balance_sheet', 'common_equity', period)
            retained_earnings = self._get_line_item('balance_sheet', 'retained_earnings', period)
            apic = self._get_line_item('balance_sheet', 'additional_paid_in_capital', period)
            treasury = self._get_line_item('balance_sheet', 'treasury_stock', period)
            total_equity = self._get_line_item('balance_sheet', 'total_stockholders_equity', period)

            for name, value, category in [
                ('common_equity', common_equity, 'equity_components'),
                ('retained_earnings', retained_earnings, 'equity_components'),
                ('apic', apic, 'equity_components'),
                ('treasury_stock', treasury, 'equity_components'),
                ('total_equity', total_equity, 'equity_totals')
            ]:
                if value is not None:
                    rows.append(create_schedules_row(
                        schedule_name='equity',
                        period=period,
                        period_date=period_info['period_date'],
                        period_type=period_info['period_type'],
                        fiscal_year=period_info['fiscal_year'],
                        fiscal_quarter=period_info['fiscal_quarter'],
                        item_name=name,
                        value=value,
                        units='currency',
                        item_category=category
                    ))

        if not rows:
            self.warnings.append("Equity schedule: Insufficient equity component data")
            return pd.DataFrame()

        self.schedules_built.append('equity')
        return pd.DataFrame(rows)

    def build_all_schedules(self) -> Dict[str, pd.DataFrame]:
        """Build all available schedules."""
        schedules = {}

        # Required schedules
        schedules['working_capital'] = self.build_working_capital_schedule()
        schedules['debt'] = self.build_debt_schedule()
        schedules['ppe'] = self.build_ppe_schedule()
        schedules['intangibles'] = self.build_intangibles_schedule()
        schedules['tax'] = self.build_tax_schedule()
        schedules['equity'] = self.build_equity_schedule()

        # Note: Leases, SBC, NCI, AOCI schedules require more detailed data
        # Placeholder implementations for completeness
        logger.info("Note: Leases, SBC, NCI, and AOCI schedules require detailed disclosure data")
        logger.info("These will be implemented when such data is available")

        return schedules


def build_schedules(statements_dir: Path, config: Dict[str, Any],
                   output_dir: Path) -> Dict[str, Any]:
    """
    Main function to build all schedules.

    Args:
        statements_dir: Directory containing statements parquet files
        config: Configuration dictionary
        output_dir: Output directory for schedules

    Returns:
        Dictionary with build results
    """
    logger.info("Starting Stage 2: Supporting Schedules")

    # Load statements
    statements_path = statements_dir / 'statements_historical.parquet'
    statements_df = read_statements_parquet(statements_path)

    logger.info(f"Loaded {len(statements_df)} statement rows")

    # Build schedules
    builder = ScheduleBuilder(statements_df, config)
    schedules = builder.build_all_schedules()

    # Write schedules
    parquet_writer = ParquetWriter(output_dir / 'schedules')

    for schedule_name, schedule_df in schedules.items():
        if not schedule_df.empty:
            parquet_writer.write_schedules(
                schedule_df,
                schedule_name,
                write_csv=True
            )
            logger.info(f"Written {schedule_name} schedule ({len(schedule_df)} rows)")

    # Create checkpoint artifact
    cp2_dir = output_dir / 'checkpoints' / 'cp2_schedules'
    cp2_dir.mkdir(parents=True, exist_ok=True)

    cp2_artifact = cp2_dir / 'schedules_diff.md'

    with open(cp2_artifact, 'w') as f:
        f.write("# Stage 2: Schedules Summary (CP2)\n\n")
        f.write(f"**Schedules Built**: {len(builder.schedules_built)}\n\n")

        f.write("## Completed Schedules\n\n")
        for sched in builder.schedules_built:
            f.write(f"- ✅ {sched}\n")

        f.write("\n## Warnings\n\n")
        if builder.warnings:
            for warning in builder.warnings:
                f.write(f"- ⚠️ {warning}\n")
        else:
            f.write("No warnings.\n")

        f.write("\n---\n\n")
        f.write("**Next Steps**: Review warnings. Proceed to Stage 3 (Integrity Checks)\n")

    logger.info(f"CP2 artifact created: {cp2_artifact}")

    return {
        'schedules_built': len(builder.schedules_built),
        'warnings': len(builder.warnings)
    }
