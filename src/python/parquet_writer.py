"""
Typed Parquet I/O with PyArrow schemas.
Ensures type safety and consistency across Python/R handoff.
"""

import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq
from pathlib import Path
from typing import Optional
import sys

# Import schemas
sys.path.append(str(Path(__file__).parent.parent.parent))
from schemas.parquet_schemas.statements import (
    STATEMENTS_SCHEMA_WITH_METADATA,
    validate_statements_df
)
from schemas.parquet_schemas.schedules import (
    SCHEDULES_SCHEMA_WITH_METADATA,
    validate_schedules_df
)


class ParquetWriter:
    """Write DataFrames to typed Parquet files with schema validation."""

    def __init__(self, output_dir: Path):
        """
        Initialize Parquet writer.

        Args:
            output_dir: Directory for output files
        """
        self.output_dir = Path(output_dir)
        self.output_dir.mkdir(parents=True, exist_ok=True)

    def write_statements(self, df: pd.DataFrame, filename: str,
                        validate: bool = True, write_csv: bool = True) -> Path:
        """
        Write statements DataFrame to Parquet (and optionally CSV).

        Args:
            df: Statements DataFrame
            filename: Output filename (without extension)
            validate: Whether to validate schema before writing
            write_csv: Whether to also write CSV version

        Returns:
            Path to Parquet file
        """
        # Validate if requested
        if validate:
            validate_statements_df(df)

        # Ensure correct date type for period_date
        if 'period_date' in df.columns:
            df['period_date'] = pd.to_datetime(df['period_date'])

        # Convert to PyArrow Table with schema
        table = pa.Table.from_pandas(
            df,
            schema=STATEMENTS_SCHEMA_WITH_METADATA,
            preserve_index=False
        )

        # Write Parquet
        parquet_path = self.output_dir / f"{filename}.parquet"
        pq.write_table(table, parquet_path, compression='snappy')

        # Write CSV if requested
        if write_csv:
            csv_path = self.output_dir / f"{filename}.csv"
            df.to_csv(csv_path, index=False)

        return parquet_path

    def write_schedules(self, df: pd.DataFrame, filename: str,
                       validate: bool = True, write_csv: bool = True) -> Path:
        """
        Write schedules DataFrame to Parquet (and optionally CSV).

        Args:
            df: Schedules DataFrame
            filename: Output filename (without extension)
            validate: Whether to validate schema before writing
            write_csv: Whether to also write CSV version

        Returns:
            Path to Parquet file
        """
        # Validate if requested
        if validate:
            validate_schedules_df(df)

        # Ensure correct date type for period_date
        if 'period_date' in df.columns:
            df['period_date'] = pd.to_datetime(df['period_date'])

        # Convert to PyArrow Table with schema
        table = pa.Table.from_pandas(
            df,
            schema=SCHEDULES_SCHEMA_WITH_METADATA,
            preserve_index=False
        )

        # Write Parquet
        parquet_path = self.output_dir / f"{filename}.parquet"
        pq.write_table(table, parquet_path, compression='snappy')

        # Write CSV if requested
        if write_csv:
            csv_path = self.output_dir / f"{filename}.csv"
            df.to_csv(csv_path, index=False)

        return parquet_path

    def read_statements(self, filename: str, validate: bool = True) -> pd.DataFrame:
        """
        Read statements Parquet file.

        Args:
            filename: Filename (with or without .parquet extension)
            validate: Whether to validate schema after reading

        Returns:
            Statements DataFrame
        """
        if not filename.endswith('.parquet'):
            filename = f"{filename}.parquet"

        parquet_path = self.output_dir / filename

        if not parquet_path.exists():
            raise FileNotFoundError(f"File not found: {parquet_path}")

        # Read with schema validation
        table = pq.read_table(parquet_path, schema=STATEMENTS_SCHEMA_WITH_METADATA)
        df = table.to_pandas()

        # Additional validation if requested
        if validate:
            validate_statements_df(df)

        return df

    def read_schedules(self, filename: str, validate: bool = True) -> pd.DataFrame:
        """
        Read schedules Parquet file.

        Args:
            filename: Filename (with or without .parquet extension)
            validate: Whether to validate schema after reading

        Returns:
            Schedules DataFrame
        """
        if not filename.endswith('.parquet'):
            filename = f"{filename}.parquet"

        parquet_path = self.output_dir / filename

        if not parquet_path.exists():
            raise FileNotFoundError(f"File not found: {parquet_path}")

        # Read with schema validation
        table = pq.read_table(parquet_path, schema=SCHEDULES_SCHEMA_WITH_METADATA)
        df = table.to_pandas()

        # Additional validation if requested
        if validate:
            validate_schedules_df(df)

        return df


def write_statements_parquet(df: pd.DataFrame, output_path: Path,
                            write_csv: bool = True) -> None:
    """
    Convenience function to write statements Parquet.

    Args:
        df: Statements DataFrame
        output_path: Path for output file (without extension)
        write_csv: Whether to also write CSV
    """
    output_dir = output_path.parent
    filename = output_path.stem

    writer = ParquetWriter(output_dir)
    writer.write_statements(df, filename, write_csv=write_csv)


def write_schedules_parquet(df: pd.DataFrame, output_path: Path,
                           write_csv: bool = True) -> None:
    """
    Convenience function to write schedules Parquet.

    Args:
        df: Schedules DataFrame
        output_path: Path for output file (without extension)
        write_csv: Whether to also write CSV
    """
    output_dir = output_path.parent
    filename = output_path.stem

    writer = ParquetWriter(output_dir)
    writer.write_schedules(df, filename, write_csv=write_csv)


def read_statements_parquet(input_path: Path) -> pd.DataFrame:
    """
    Convenience function to read statements Parquet.

    Args:
        input_path: Path to Parquet file

    Returns:
        Statements DataFrame
    """
    input_dir = input_path.parent
    filename = input_path.name

    writer = ParquetWriter(input_dir)
    return writer.read_statements(filename)


def read_schedules_parquet(input_path: Path) -> pd.DataFrame:
    """
    Convenience function to read schedules Parquet.

    Args:
        input_path: Path to Parquet file

    Returns:
        Schedules DataFrame
    """
    input_dir = input_path.parent
    filename = input_path.name

    writer = ParquetWriter(input_dir)
    return writer.read_schedules(filename)
