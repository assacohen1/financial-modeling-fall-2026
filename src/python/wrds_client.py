"""
WRDS/Compustat API client with credential management and retry logic.
"""

import os
import time
import logging
from pathlib import Path
from typing import Dict, List, Optional, Tuple, Any
import pandas as pd
import yaml

logger = logging.getLogger(__name__)


class WRDSClient:
    """Client for accessing WRDS/Compustat data."""

    def __init__(self, max_retries: int = 3, retry_delay: int = 5):
        """
        Initialize WRDS client.

        Args:
            max_retries: Maximum number of retry attempts
            retry_delay: Base delay in seconds between retries (exponential backoff)
        """
        self.max_retries = max_retries
        self.retry_delay = retry_delay
        self.connection = None
        self._connect()

    def _load_credentials(self) -> Tuple[str, str]:
        """
        Load WRDS credentials from multiple sources (checked in order).

        Returns:
            Tuple of (username, password)

        Raises:
            ValueError if credentials not found
        """
        # 1. Check environment variables
        username = os.environ.get('WRDS_USERNAME')
        password = os.environ.get('WRDS_PASSWORD')

        if username and password:
            logger.info("Loaded WRDS credentials from environment variables")
            return username, password

        # 2. Check ~/.wrds_credentials
        home_cred_file = Path.home() / '.wrds_credentials'
        if home_cred_file.exists():
            logger.info(f"Loading WRDS credentials from {home_cred_file}")
            try:
                with open(home_cred_file, 'r') as f:
                    creds = {}
                    for line in f:
                        line = line.strip()
                        if '=' in line and not line.startswith('#'):
                            key, val = line.split('=', 1)
                            creds[key.strip()] = val.strip()

                    username = creds.get('username')
                    password = creds.get('password')

                    if username and password:
                        return username, password
            except Exception as e:
                logger.warning(f"Failed to parse {home_cred_file}: {e}")

        # 3. Check config/wrds_credentials.yaml
        config_cred_file = Path(__file__).parent.parent.parent / 'config' / 'wrds_credentials.yaml'
        if config_cred_file.exists():
            logger.info(f"Loading WRDS credentials from {config_cred_file}")
            try:
                with open(config_cred_file, 'r') as f:
                    creds = yaml.safe_load(f)
                    wrds_config = creds.get('wrds', {})
                    username = wrds_config.get('username')
                    password = wrds_config.get('password')

                    if username and password:
                        return username, password
            except Exception as e:
                logger.warning(f"Failed to parse {config_cred_file}: {e}")

        raise ValueError(
            "WRDS credentials not found. Please set one of:\n"
            "1. Environment variables: WRDS_USERNAME, WRDS_PASSWORD\n"
            "2. File: ~/.wrds_credentials (format: username=..., password=...)\n"
            "3. File: config/wrds_credentials.yaml"
        )

    def _connect(self) -> None:
        """Establish connection to WRDS."""
        try:
            import wrds
        except ImportError:
            raise ImportError(
                "WRDS package not installed. Install with: pip install wrds"
            )

        username, password = self._load_credentials()

        logger.info("Connecting to WRDS...")
        try:
            self.connection = wrds.Connection(wrds_username=username)
            logger.info("Successfully connected to WRDS")
        except Exception as e:
            logger.error(f"Failed to connect to WRDS: {e}")
            raise

    def _retry_query(self, query: str, **kwargs) -> pd.DataFrame:
        """
        Execute SQL query with retry logic.

        Args:
            query: SQL query string
            **kwargs: Additional arguments to pass to raw_sql

        Returns:
            DataFrame with query results

        Raises:
            Exception if all retries fail
        """
        last_exception = None

        for attempt in range(self.max_retries):
            try:
                logger.debug(f"Executing query (attempt {attempt + 1}/{self.max_retries})")
                df = self.connection.raw_sql(query, **kwargs)
                logger.info(f"Query returned {len(df)} rows")
                return df
            except Exception as e:
                last_exception = e
                logger.warning(f"Query attempt {attempt + 1} failed: {e}")

                if attempt < self.max_retries - 1:
                    # Exponential backoff
                    delay = self.retry_delay * (2 ** attempt)
                    logger.info(f"Retrying in {delay} seconds...")
                    time.sleep(delay)

        # All retries failed
        logger.error(f"Query failed after {self.max_retries} attempts")
        raise last_exception

    def get_company_info(self, ticker: str) -> Dict[str, Any]:
        """
        Get basic company information.

        Args:
            ticker: Stock ticker symbol

        Returns:
            Dictionary with company metadata
        """
        query = f"""
        SELECT
            gvkey,
            conm as company_name,
            tic as ticker,
            cik,
            sic,
            naics,
            loc as location,
            fyr as fiscal_year_end
        FROM comp.company
        WHERE tic = '{ticker.upper()}'
        AND NOT (indfmt = 'FS')
        LIMIT 1
        """

        df = self._retry_query(query)

        if df.empty:
            raise ValueError(f"Ticker '{ticker}' not found in Compustat")

        # Convert to dict
        info = df.iloc[0].to_dict()

        # Clean up NaN values
        info = {k: (v if pd.notna(v) else None) for k, v in info.items()}

        logger.info(f"Found company: {info['company_name']} (CIK: {info['cik']}, SIC: {info['sic']})")
        return info

    def get_fundamentals_annual(self, ticker: str, start_year: Optional[int] = None,
                               end_year: Optional[int] = None) -> pd.DataFrame:
        """
        Get annual fundamental data from Compustat.

        Args:
            ticker: Stock ticker symbol
            start_year: Starting fiscal year (optional)
            end_year: Ending fiscal year (optional)

        Returns:
            DataFrame with annual fundamentals
        """
        # Build WHERE clause
        where_clauses = [
            f"tic = '{ticker.upper()}'",
            "indfmt = 'INDL'",  # Industrial format
            "datafmt = 'STD'",  # Standardized format
            "popsrc = 'D'",     # Populated source
            "consol = 'C'"      # Consolidated
        ]

        if start_year:
            where_clauses.append(f"fyear >= {start_year}")

        if end_year:
            where_clauses.append(f"fyear <= {end_year}")

        where_clause = " AND ".join(where_clauses)

        # Comprehensive list of Compustat items (Income Statement, Balance Sheet, Cash Flow)
        query = f"""
        SELECT
            -- Identifiers
            gvkey,
            datadate,
            fyear,
            fyr,

            -- Income Statement
            revt,     -- Revenue Total
            cogs,     -- Cost of Goods Sold
            xsga,     -- SG&A Expense
            xrd,      -- R&D Expense
            dp,       -- Depreciation & Amortization
            xint,     -- Interest Expense
            txt,      -- Income Taxes Total
            ni,       -- Net Income
            ebitda,   -- EBITDA
            oibdp,    -- Operating Income Before Depreciation
            ebit,     -- EBIT
            gp,       -- Gross Profit
            sale,     -- Sales/Revenue

            -- Balance Sheet - Assets
            at,       -- Total Assets
            act,      -- Current Assets
            che,      -- Cash and Equivalents
            rect,     -- Receivables Total
            invt,     -- Inventories Total
            aco,      -- Other Current Assets
            ppent,    -- PP&E Net
            ppegt,    -- PP&E Gross
            gdwl,     -- Goodwill
            intan,    -- Intangibles
            ao,       -- Other Assets

            -- Balance Sheet - Liabilities
            lt,       -- Total Liabilities
            lct,      -- Current Liabilities
            dlc,      -- Debt in Current Liabilities
            ap,       -- Accounts Payable
            txp,      -- Income Taxes Payable
            lco,      -- Other Current Liabilities
            dltt,     -- Long-Term Debt Total
            lo,       -- Other Liabilities

            -- Balance Sheet - Equity
            seq,      -- Stockholders Equity Total
            ceq,      -- Common Equity
            re,       -- Retained Earnings
            pstk,     -- Preferred Stock
            caps,     -- Capital Surplus/APIC
            tstkp,    -- Treasury Stock

            -- Cash Flow Statement
            oancf,    -- Operating Activities Net Cash Flow
            ivncf,    -- Investing Activities Net Cash Flow
            fincf,    -- Financing Activities Net Cash Flow
            dv,       -- Dividends
            capx,     -- Capital Expenditures
            sppe,     -- Sale of PP&E
            aqc,      -- Acquisitions

            -- Additional items
            csho,     -- Common Shares Outstanding
            prcc_f,   -- Price Close Fiscal Year
            mkvalt,   -- Market Value Total
            emp,      -- Employees

            -- Ratios (pre-calculated)
            debt_at,  -- Debt/Assets
            roe,      -- ROE
            roa,      -- ROA

            -- Segment data (if available)
            ssnumer   -- Number of business segments

        FROM comp.funda
        WHERE {where_clause}
        ORDER BY datadate
        """

        df = self._retry_query(query)

        if df.empty:
            raise ValueError(f"No annual data found for ticker '{ticker}'")

        logger.info(f"Retrieved {len(df)} years of annual data for {ticker}")
        return df

    def get_fundamentals_quarterly(self, ticker: str, start_date: Optional[str] = None,
                                  end_date: Optional[str] = None) -> pd.DataFrame:
        """
        Get quarterly fundamental data from Compustat.

        Args:
            ticker: Stock ticker symbol
            start_date: Starting date in YYYY-MM-DD format (optional)
            end_date: Ending date in YYYY-MM-DD format (optional)

        Returns:
            DataFrame with quarterly fundamentals
        """
        where_clauses = [
            f"tic = '{ticker.upper()}'",
            "indfmt = 'INDL'",
            "datafmt = 'STD'",
            "popsrc = 'D'",
            "consol = 'C'"
        ]

        if start_date:
            where_clauses.append(f"datadate >= '{start_date}'")

        if end_date:
            where_clauses.append(f"datadate <= '{end_date}'")

        where_clause = " AND ".join(where_clauses)

        query = f"""
        SELECT
            -- Identifiers
            gvkey,
            datadate,
            fyearq,
            fqtr,

            -- Income Statement
            revtq,    -- Revenue Total
            cogsq,    -- Cost of Goods Sold
            xsgaq,    -- SG&A Expense
            xrdq,     -- R&D Expense
            dpq,      -- Depreciation & Amortization
            xintq,    -- Interest Expense
            txtq,     -- Income Taxes
            niq,      -- Net Income
            oibdpq,   -- Operating Income Before Depreciation
            ebitq,    -- EBIT

            -- Balance Sheet
            atq,      -- Total Assets
            actq,     -- Current Assets
            cheq,     -- Cash and Equivalents
            rectq,    -- Receivables
            invtq,    -- Inventories
            ppegtq,   -- PP&E Gross
            ppentq,   -- PP&E Net

            ltq,      -- Total Liabilities
            lctq,     -- Current Liabilities
            dlcq,     -- Current Debt
            dlttq,    -- Long-Term Debt

            seqq,     -- Stockholders Equity
            ceqq,     -- Common Equity

            -- Cash Flow
            oancfq,   -- Operating Cash Flow
            ivncfq,   -- Investing Cash Flow
            fincfq,   -- Financing Cash Flow
            capxq,    -- Capex

            -- Additional
            cshoq,    -- Shares Outstanding
            prccq     -- Price Close Quarter

        FROM comp.fundq
        WHERE {where_clause}
        ORDER BY datadate
        """

        df = self._retry_query(query)

        if df.empty:
            logger.warning(f"No quarterly data found for ticker '{ticker}'")
            return pd.DataFrame()

        logger.info(f"Retrieved {len(df)} quarters of data for {ticker}")
        return df

    def get_segment_data(self, gvkey: str, year: int) -> pd.DataFrame:
        """
        Get business segment data if available.

        Args:
            gvkey: Company GVKEY
            year: Fiscal year

        Returns:
            DataFrame with segment data (empty if not available)
        """
        query = f"""
        SELECT
            gvkey,
            datadate,
            stype,      -- Segment type
            sid,        -- Segment ID
            snms,       -- Segment name
            sales,      -- Segment sales
            ope,        -- Segment operating profit
            ia          -- Segment identifiable assets
        FROM comp.segs
        WHERE gvkey = '{gvkey}'
        AND year(datadate) = {year}
        AND stype = 'BUSSEG'
        ORDER BY sid
        """

        try:
            df = self._retry_query(query)
            if not df.empty:
                logger.info(f"Retrieved segment data for {gvkey} (year {year}): {len(df)} segments")
            return df
        except Exception as e:
            logger.warning(f"Could not retrieve segment data: {e}")
            return pd.DataFrame()

    def close(self) -> None:
        """Close WRDS connection."""
        if self.connection:
            self.connection.close()
            logger.info("WRDS connection closed")

    def __enter__(self):
        """Context manager entry."""
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        """Context manager exit."""
        self.close()
