"""
Utility functions for the three-statement model skill.
Includes hashing, normalization, and common helper functions.
"""

import hashlib
import json
import re
from typing import Any, Dict, List, Optional, Union
from datetime import datetime, date
from decimal import Decimal
import pandas as pd
import numpy as np


def compute_sha256(data: Union[str, bytes, Dict, pd.DataFrame]) -> str:
    """
    Compute SHA-256 hash of input data.

    Args:
        data: String, bytes, dict, or DataFrame to hash

    Returns:
        Hexadecimal SHA-256 hash string
    """
    if isinstance(data, pd.DataFrame):
        # Sort columns and rows for consistency
        data = data.sort_index(axis=1).sort_index(axis=0)
        data_str = data.to_json(orient='split', date_format='iso')
        data_bytes = data_str.encode('utf-8')
    elif isinstance(data, dict):
        # Sort keys for consistency
        data_str = json.dumps(data, sort_keys=True, default=str)
        data_bytes = data_str.encode('utf-8')
    elif isinstance(data, str):
        data_bytes = data.encode('utf-8')
    elif isinstance(data, bytes):
        data_bytes = data
    else:
        raise TypeError(f"Unsupported type for hashing: {type(data)}")

    return hashlib.sha256(data_bytes).hexdigest()


def normalize_line_item_name(name: str) -> str:
    """
    Normalize a line item name to standard format.

    Args:
        name: Raw line item name

    Returns:
        Normalized name (lowercase, underscores, no special chars)
    """
    # Convert to lowercase
    normalized = name.lower()

    # Replace common patterns
    normalized = re.sub(r'[&\+]', '_and_', normalized)
    normalized = re.sub(r'[\(\)\[\]]', '', normalized)
    normalized = re.sub(r'[,\.]', '', normalized)

    # Replace whitespace and hyphens with underscores
    normalized = re.sub(r'[\s\-/]+', '_', normalized)

    # Remove multiple consecutive underscores
    normalized = re.sub(r'_+', '_', normalized)

    # Strip leading/trailing underscores
    normalized = normalized.strip('_')

    return normalized


def parse_period(period_str: str) -> Dict[str, Any]:
    """
    Parse a period string into structured components.

    Handles formats like:
    - 'FY-2024-12-31' (fiscal year end)
    - 'Q1-2024-03-31' (fiscal quarter)
    - '2024-12-31' (ISO date)

    Args:
        period_str: Period string to parse

    Returns:
        Dict with keys: period_type, year, quarter, date
    """
    # Try FY format
    fy_match = re.match(r'FY-(\d{4})-(\d{2})-(\d{2})', period_str)
    if fy_match:
        year, month, day = fy_match.groups()
        return {
            'period_type': 'annual',
            'year': int(year),
            'quarter': None,
            'date': datetime(int(year), int(month), int(day)).date()
        }

    # Try Q format
    q_match = re.match(r'Q(\d)-(\d{4})-(\d{2})-(\d{2})', period_str)
    if q_match:
        quarter, year, month, day = q_match.groups()
        return {
            'period_type': 'quarterly',
            'year': int(year),
            'quarter': int(quarter),
            'date': datetime(int(year), int(month), int(day)).date()
        }

    # Try ISO date
    try:
        parsed_date = datetime.fromisoformat(period_str).date()
        return {
            'period_type': 'unknown',
            'year': parsed_date.year,
            'quarter': None,
            'date': parsed_date
        }
    except ValueError:
        raise ValueError(f"Cannot parse period string: {period_str}")


def format_period(period_date: date, period_type: str = 'annual',
                  quarter: Optional[int] = None) -> str:
    """
    Format a period date into standard string format.

    Args:
        period_date: Date object
        period_type: 'annual' or 'quarterly'
        quarter: Quarter number (1-4) if quarterly

    Returns:
        Formatted period string
    """
    date_str = period_date.strftime('%Y-%m-%d')

    if period_type == 'annual':
        return f'FY-{date_str}'
    elif period_type == 'quarterly':
        if quarter is None:
            raise ValueError("Quarter required for quarterly periods")
        return f'Q{quarter}-{date_str}'
    else:
        return date_str


def safe_divide(numerator: Union[float, int, np.ndarray, pd.Series],
                denominator: Union[float, int, np.ndarray, pd.Series],
                default: float = np.nan) -> Union[float, np.ndarray, pd.Series]:
    """
    Safely divide, handling zero denominators.

    Args:
        numerator: Numerator value(s)
        denominator: Denominator value(s)
        default: Value to return when denominator is zero (default: np.nan)

    Returns:
        Result of division, with default where denominator is zero
    """
    if isinstance(denominator, (pd.Series, np.ndarray)):
        result = np.where(
            np.abs(denominator) < 1e-9,
            default,
            numerator / denominator
        )
        if isinstance(denominator, pd.Series):
            result = pd.Series(result, index=denominator.index)
        return result
    else:
        if abs(denominator) < 1e-9:
            return default
        return numerator / denominator


def calculate_cagr(start_value: float, end_value: float, periods: int) -> float:
    """
    Calculate compound annual growth rate.

    Args:
        start_value: Starting value
        end_value: Ending value
        periods: Number of periods

    Returns:
        CAGR as decimal (e.g., 0.05 for 5%)
        Returns np.nan if start_value is zero or negative
        Returns np.inf if end_value is positive and start_value is zero
    """
    if periods <= 0:
        return np.nan

    if start_value <= 0:
        if end_value > 0:
            return np.inf
        else:
            return np.nan

    if end_value <= 0:
        return np.nan

    return (end_value / start_value) ** (1 / periods) - 1


def calculate_average_ratio(numerator_series: pd.Series,
                            denominator_series: pd.Series,
                            periods: int = 3) -> float:
    """
    Calculate average ratio over trailing periods.

    Args:
        numerator_series: Numerator time series
        denominator_series: Denominator time series
        periods: Number of trailing periods to average

    Returns:
        Average ratio
    """
    # Take last N periods
    num_recent = numerator_series.tail(periods)
    denom_recent = denominator_series.tail(periods)

    # Calculate ratio for each period
    ratios = []
    for num, denom in zip(num_recent, denom_recent):
        if abs(denom) > 1e-9:
            ratios.append(num / denom)

    if not ratios:
        return 0.0

    return np.mean(ratios)


def is_outlier(value: float, series: pd.Series, n_std: float = 2.0) -> bool:
    """
    Check if a value is an outlier in a series.

    Args:
        value: Value to check
        series: Time series for context
        n_std: Number of standard deviations for outlier threshold

    Returns:
        True if value is an outlier
    """
    if len(series) < 3:
        return False

    mean = series.mean()
    std = series.std()

    if std < 1e-9:
        return False

    z_score = abs(value - mean) / std
    return z_score > n_std


def format_currency(value: float, decimals: int = 0) -> str:
    """
    Format a value as currency.

    Args:
        value: Numeric value
        decimals: Number of decimal places

    Returns:
        Formatted string (e.g., "$1,234,567" or "$1,234.56")
    """
    if pd.isna(value):
        return "N/A"

    if abs(value) >= 1e9:
        return f"${value/1e9:,.{decimals}f}B"
    elif abs(value) >= 1e6:
        return f"${value/1e6:,.{decimals}f}M"
    elif abs(value) >= 1e3:
        return f"${value/1e3:,.{decimals}f}K"
    else:
        return f"${value:,.{decimals}f}"


def format_percentage(value: float, decimals: int = 1) -> str:
    """
    Format a decimal as percentage.

    Args:
        value: Decimal value (e.g., 0.05 for 5%)
        decimals: Number of decimal places

    Returns:
        Formatted string (e.g., "5.0%")
    """
    if pd.isna(value):
        return "N/A"

    return f"{value*100:.{decimals}f}%"


def validate_statement_completeness(df: pd.DataFrame,
                                    required_items: List[str]) -> List[str]:
    """
    Check if required line items are present in a statement.

    Args:
        df: Statement DataFrame (with 'line_item' column)
        required_items: List of required line item names

    Returns:
        List of missing line items
    """
    if 'line_item' not in df.columns:
        raise ValueError("DataFrame must have 'line_item' column")

    present_items = set(df['line_item'].unique())
    required_set = set(required_items)

    missing = required_set - present_items
    return sorted(list(missing))


def create_run_timestamp() -> str:
    """
    Create a standardized timestamp for this run.

    Returns:
        ISO format timestamp string
    """
    return datetime.utcnow().isoformat() + 'Z'


def load_config(config_path: str) -> Dict[str, Any]:
    """
    Load YAML configuration file.

    Args:
        config_path: Path to YAML file

    Returns:
        Configuration dictionary
    """
    import yaml

    with open(config_path, 'r') as f:
        return yaml.safe_load(f)


def merge_configs(default_config: Dict, user_config: Optional[Dict]) -> Dict:
    """
    Merge user configuration with defaults (deep merge).

    Args:
        default_config: Default configuration
        user_config: User overrides (or None)

    Returns:
        Merged configuration
    """
    if user_config is None:
        return default_config.copy()

    def deep_merge(base: Dict, override: Dict) -> Dict:
        """Recursively merge dictionaries."""
        result = base.copy()

        for key, value in override.items():
            if key in result and isinstance(result[key], dict) and isinstance(value, dict):
                result[key] = deep_merge(result[key], value)
            else:
                result[key] = value

        return result

    return deep_merge(default_config, user_config)
