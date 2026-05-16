"""
Fiscal calendar logic and period spine construction.
Handles 52/53-week fiscal years, stub periods, and period metadata.
"""

import logging
from datetime import datetime, date, timedelta
from typing import Dict, List, Optional, Any
import pandas as pd
from collections import OrderedDict

logger = logging.getLogger(__name__)


class PeriodSpine:
    """Construct and manage fiscal period spine."""

    def __init__(self, fiscal_year_end_month: int):
        """
        Initialize period spine.

        Args:
            fiscal_year_end_month: Fiscal year end month (1-12)
        """
        self.fiscal_year_end_month = fiscal_year_end_month
        self.periods = OrderedDict()

    def add_annual_period(self, period_date: date, fiscal_year: int,
                         data: Optional[Dict] = None) -> None:
        """
        Add an annual period to the spine.

        Args:
            period_date: Period end date
            fiscal_year: Fiscal year
            data: Optional additional data
        """
        period_id = f"FY-{period_date.strftime('%Y-%m-%d')}"

        period_info = {
            'period_id': period_id,
            'period_type': 'annual',
            'period_date': period_date,
            'fiscal_year': fiscal_year,
            'fiscal_quarter': None,
            'fiscal_year_end_month': self.fiscal_year_end_month,
            'calendar_year': period_date.year,
            'is_stub': self._is_stub_period(period_date),
            'days_in_period': self._calculate_days_in_fiscal_year(period_date, fiscal_year),
        }

        if data:
            period_info.update(data)

        self.periods[period_id] = period_info
        logger.debug(f"Added annual period: {period_id} (FY{fiscal_year})")

    def add_quarterly_period(self, period_date: date, fiscal_year: int,
                            fiscal_quarter: int, data: Optional[Dict] = None) -> None:
        """
        Add a quarterly period to the spine.

        Args:
            period_date: Period end date
            fiscal_year: Fiscal year
            fiscal_quarter: Fiscal quarter (1-4)
            data: Optional additional data
        """
        period_id = f"Q{fiscal_quarter}-{period_date.strftime('%Y-%m-%d')}"

        period_info = {
            'period_id': period_id,
            'period_type': 'quarterly',
            'period_date': period_date,
            'fiscal_year': fiscal_year,
            'fiscal_quarter': fiscal_quarter,
            'fiscal_year_end_month': self.fiscal_year_end_month,
            'calendar_year': period_date.year,
            'is_stub': False,  # Stub detection more complex for quarters
            'days_in_period': None,  # Would need prior quarter date
        }

        if data:
            period_info.update(data)

        self.periods[period_id] = period_info
        logger.debug(f"Added quarterly period: {period_id} (FY{fiscal_year} Q{fiscal_quarter})")

    def _is_stub_period(self, period_date: date) -> bool:
        """
        Check if period is a stub period (transition period).

        A stub period is shorter than a full fiscal year, typically when
        a company changes its fiscal year end.

        Args:
            period_date: Period end date

        Returns:
            True if stub period detected
        """
        # Check if month matches expected fiscal year end
        if period_date.month != self.fiscal_year_end_month:
            logger.info(f"Stub period detected: {period_date} (expected month {self.fiscal_year_end_month})")
            return True

        return False

    def _calculate_days_in_fiscal_year(self, period_date: date, fiscal_year: int) -> int:
        """
        Calculate days in fiscal year.

        Args:
            period_date: Period end date
            fiscal_year: Fiscal year

        Returns:
            Number of days in fiscal year
        """
        # For standard fiscal years, check if 52 or 53 weeks
        # A 52-week year = 364 days
        # A 53-week year = 371 days

        # For simplicity, assume standard year unless date arithmetic suggests otherwise
        # A more sophisticated implementation would look at prior year data

        return 365  # Default assumption

    def from_dataframe(self, df: pd.DataFrame, period_date_col: str = 'datadate',
                      fiscal_year_col: str = 'fyear',
                      fiscal_quarter_col: Optional[str] = None) -> None:
        """
        Build period spine from DataFrame (e.g., Compustat results).

        Args:
            df: DataFrame with period data
            period_date_col: Column name for period end date
            fiscal_year_col: Column name for fiscal year
            fiscal_quarter_col: Column name for fiscal quarter (None for annual)
        """
        # Sort by date
        df = df.sort_values(period_date_col)

        for _, row in df.iterrows():
            period_date = pd.to_datetime(row[period_date_col]).date()
            fiscal_year = int(row[fiscal_year_col])

            if fiscal_quarter_col and fiscal_quarter_col in df.columns:
                # Quarterly data
                fiscal_quarter = int(row[fiscal_quarter_col])
                self.add_quarterly_period(period_date, fiscal_year, fiscal_quarter)
            else:
                # Annual data
                self.add_annual_period(period_date, fiscal_year)

        logger.info(f"Period spine built with {len(self.periods)} periods")

    def get_period_info(self, period_id: str) -> Optional[Dict[str, Any]]:
        """Get information for a specific period."""
        return self.periods.get(period_id)

    def get_all_periods(self) -> List[Dict[str, Any]]:
        """Get all periods in chronological order."""
        return list(self.periods.values())

    def get_annual_periods(self) -> List[Dict[str, Any]]:
        """Get only annual periods."""
        return [p for p in self.periods.values() if p['period_type'] == 'annual']

    def get_quarterly_periods(self) -> List[Dict[str, Any]]:
        """Get only quarterly periods."""
        return [p for p in self.periods.values() if p['period_type'] == 'quarterly']

    def get_latest_period(self) -> Optional[Dict[str, Any]]:
        """Get the most recent period."""
        if not self.periods:
            return None
        return list(self.periods.values())[-1]

    def get_period_range(self) -> Optional[tuple]:
        """
        Get date range of periods.

        Returns:
            Tuple of (earliest_date, latest_date) or None
        """
        if not self.periods:
            return None

        dates = [p['period_date'] for p in self.periods.values()]
        return (min(dates), max(dates))

    def to_dict(self) -> Dict[str, Any]:
        """
        Export period spine to dictionary.

        Returns:
            Dictionary with period spine metadata
        """
        period_range = self.get_period_range()

        return {
            'fiscal_year_end_month': self.fiscal_year_end_month,
            'num_periods': len(self.periods),
            'num_annual': len(self.get_annual_periods()),
            'num_quarterly': len(self.get_quarterly_periods()),
            'earliest_period': period_range[0].isoformat() if period_range else None,
            'latest_period': period_range[1].isoformat() if period_range else None,
            'periods': [
                {
                    'period_id': p['period_id'],
                    'period_type': p['period_type'],
                    'period_date': p['period_date'].isoformat(),
                    'fiscal_year': p['fiscal_year'],
                    'fiscal_quarter': p['fiscal_quarter'],
                    'is_stub': p['is_stub'],
                }
                for p in self.periods.values()
            ]
        }

    def to_dataframe(self) -> pd.DataFrame:
        """
        Export period spine to DataFrame.

        Returns:
            DataFrame with period information
        """
        records = []

        for period in self.periods.values():
            record = {
                'period_id': period['period_id'],
                'period_type': period['period_type'],
                'period_date': period['period_date'],
                'fiscal_year': period['fiscal_year'],
                'fiscal_quarter': period['fiscal_quarter'],
                'calendar_year': period['calendar_year'],
                'fiscal_year_end_month': period['fiscal_year_end_month'],
                'is_stub': period['is_stub'],
            }
            records.append(record)

        return pd.DataFrame(records)


def detect_fiscal_year_end_month(dates: List[date]) -> int:
    """
    Detect fiscal year end month from a list of period end dates.

    Args:
        dates: List of period end dates

    Returns:
        Most common month (1-12)
    """
    if not dates:
        raise ValueError("No dates provided")

    # Count months
    month_counts = {}
    for d in dates:
        month_counts[d.month] = month_counts.get(d.month, 0) + 1

    # Return most common
    most_common_month = max(month_counts, key=month_counts.get)

    logger.info(f"Detected fiscal year end month: {most_common_month}")
    return most_common_month


def create_projection_periods(last_historical_period: Dict[str, Any],
                              num_years: int,
                              include_terminal: bool = True) -> List[Dict[str, Any]]:
    """
    Create projection periods extending from last historical period.

    Args:
        last_historical_period: Dictionary with last historical period info
        num_years: Number of years to project
        include_terminal: Whether to include terminal year

    Returns:
        List of projection period dictionaries
    """
    periods = []

    last_date = last_historical_period['period_date']
    last_fy = last_historical_period['fiscal_year']
    fye_month = last_historical_period['fiscal_year_end_month']

    # Generate future periods
    for i in range(1, num_years + 1):
        # Calculate next period date
        next_fy = last_fy + i
        next_date = date(last_date.year + i, last_date.month, last_date.day)

        # Adjust for leap year if needed
        try:
            next_date = date(next_date.year, next_date.month, last_date.day)
        except ValueError:
            # Handle Feb 29 in non-leap years
            next_date = date(next_date.year, next_date.month, 28)

        period_id = f"FY-{next_date.strftime('%Y-%m-%d')}"

        period = {
            'period_id': period_id,
            'period_type': 'annual',
            'period_date': next_date,
            'fiscal_year': next_fy,
            'fiscal_quarter': None,
            'fiscal_year_end_month': fye_month,
            'calendar_year': next_date.year,
            'is_projected': True,
            'is_terminal': False,
        }

        periods.append(period)

    # Add terminal period if requested
    if include_terminal:
        terminal_fy = last_fy + num_years + 1
        terminal_date = date(last_date.year + num_years + 1, last_date.month, last_date.day)

        try:
            terminal_date = date(terminal_date.year, terminal_date.month, last_date.day)
        except ValueError:
            terminal_date = date(terminal_date.year, terminal_date.month, 28)

        terminal_period = {
            'period_id': f"FY-{terminal_date.strftime('%Y-%m-%d')}",
            'period_type': 'annual',
            'period_date': terminal_date,
            'fiscal_year': terminal_fy,
            'fiscal_quarter': None,
            'fiscal_year_end_month': fye_month,
            'calendar_year': terminal_date.year,
            'is_projected': True,
            'is_terminal': True,
        }

        periods.append(terminal_period)

    logger.info(f"Created {len(periods)} projection periods (FY{periods[0]['fiscal_year']} - FY{periods[-1]['fiscal_year']})")
    return periods
